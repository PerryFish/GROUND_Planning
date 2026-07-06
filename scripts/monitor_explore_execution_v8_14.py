#!/usr/bin/env python3
import argparse
import csv
import json
import math
import os
import subprocess
import sys
import time


def write_outputs(args, result, events):
    with open(args.output_json, "w", encoding="utf-8") as f:
        json.dump(result, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# Explore Execution Watchdog V8.14\n\n")
        for k, v in result.items():
            f.write(f"{k}={v}\n")
    with open(args.output_csv, "w", newline="", encoding="utf-8") as f:
        w = csv.writer(f)
        w.writerow(["event_time", "event", "detail"])
        w.writerows(events)
    print(json.dumps(result, sort_keys=True))


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--run-dir", required=True)
    ap.add_argument("--base-frame", default=os.environ.get("NAV2_BASE_FRAME", "base_link"))
    ap.add_argument("--params-file", required=True)
    ap.add_argument("--timeout-sec", type=float, default=float(os.environ.get("V8_14_EXPLORE_TIMEOUT_SEC", "360")))
    ap.add_argument("--target-distance-m", type=float, default=float(os.environ.get("V8_14_EXPLORE_TARGET_DISTANCE_M", "3.0")))
    ap.add_argument("--output-json", required=True)
    ap.add_argument("--output-md", required=True)
    ap.add_argument("--output-csv", required=True)
    args = ap.parse_args()
    root = "/home/nuaa/ZHY/Ground_Explore_v4"
    events = []
    result = {
        "explore_lite_started": "NO",
        "explore_profile_switch_count": 0,
        "frontier_or_goal_count": 0,
        "path_count": 0,
        "cmd_vel_nonzero_count": 0,
        "explore_odom_distance_m": 0.0,
        "path_without_cmd_vel_events": 0,
        "cmd_vel_without_odom_events": 0,
        "goal_no_progress_events": 0,
        "same_goal_too_long_events": 0,
        "costmap_clear_count": 0,
        "goal_cancel_count": 0,
        "goal_reissue_count": 0,
        "fallback_frontier_used": "NO",
        "fallback_frontier_goal_count": 0,
        "fallback_frontier_success": "NO",
        "explore_execution_result": "FAIL",
        "explore_completion_reason": "FAIL",
        "failure_class": "EXPLORE_NO_GOAL_SENT",
    }
    try:
        import rclpy
        from geometry_msgs.msg import Twist, PoseStamped
        from nav_msgs.msg import Odometry, OccupancyGrid, Path
        from visualization_msgs.msg import MarkerArray
        from rclpy.node import Node
    except Exception as exc:
        result["failure_class"] = f"IMPORT_FAILED:{exc}"
        write_outputs(args, result, events)
        return 2

    class N(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_14_execution_watchdog")
            self.odom = []
            self.last_cmd_time = 0.0
            self.last_path_time = 0.0
            self.last_frontier_time = 0.0
            self.map_count = 0
            self.goal_count = 0
            self.create_subscription(Odometry, "/odom", self.on_odom, 10)
            self.create_subscription(Twist, "/cmd_vel", self.on_cmd, 10)
            self.create_subscription(Path, "/plan", self.on_path, 10)
            self.create_subscription(OccupancyGrid, "/map", lambda _m: setattr(self, "map_count", self.map_count + 1), 10)
            self.create_subscription(PoseStamped, "/goal_pose", self.on_goal, 10)
            for topic in ["/explore/frontiers", "/explore_node/frontiers", "/explore/frontier_markers", "/visualization_marker_array"]:
                self.create_subscription(MarkerArray, topic, self.on_frontier, 10)

        def on_odom(self, msg):
            self.odom.append(msg)

        def on_cmd(self, msg):
            if abs(msg.linear.x) > 1e-4 or abs(msg.angular.z) > 1e-4:
                self.last_cmd_time = time.time()
                result["cmd_vel_nonzero_count"] += 1

        def on_path(self, msg):
            if len(msg.poses) > 0:
                self.last_path_time = time.time()
                result["path_count"] += 1

        def on_frontier(self, msg):
            if getattr(msg, "markers", []):
                self.last_frontier_time = time.time()
                result["frontier_or_goal_count"] += 1

        def on_goal(self, _msg):
            self.goal_count += 1
            result["frontier_or_goal_count"] += 1

    env = os.environ.copy()
    env["GROUND_EXPLORE_RUN_DIR"] = args.run_dir
    log = os.path.join(args.run_dir, "logs", "explore_lite_v8_14.log")
    proc = subprocess.Popen(["ros2", "run", "explore_lite", "explore", "--ros-args", "--params-file", args.params_file], stdout=open(log, "w"), stderr=subprocess.STDOUT, env=env)
    result["explore_lite_started"] = "YES"
    rclpy.init(args=None)
    node = N()
    deadline = time.time() + args.timeout_sec
    path_no_cmd_timeout = float(os.environ.get("V8_14_PATH_NO_CMD_TIMEOUT_SEC", "12"))
    cmd_no_odom_timeout = float(os.environ.get("V8_14_CMD_NO_ODOM_TIMEOUT_SEC", "12"))
    map_stall_timeout = float(os.environ.get("V8_14_MAP_STALL_TIMEOUT_SEC", "60"))
    first_success = os.environ.get("V8_14_RETURN_HOME_AFTER_FIRST_SUCCESS", "NO") == "YES"
    initial = None
    last_progress_dist = 0.0
    last_map_or_goal = time.time()
    clear_script = os.path.join(root, "scripts", "clear_nav2_costmaps_v8_10.sh")
    last_status_print = 0.0
    started_at = time.time()
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.2)
        now = time.time()
        if node.odom and initial is None:
            initial = node.odom[0]
        if initial is not None and node.odom:
            dx = node.odom[-1].pose.pose.position.x - initial.pose.pose.position.x
            dy = node.odom[-1].pose.pose.position.y - initial.pose.pose.position.y
            dist = math.hypot(dx, dy)
            result["explore_odom_distance_m"] = round(dist, 4)
            if dist - last_progress_dist >= 0.05:
                last_progress_dist = dist
        if result["frontier_or_goal_count"] > 0 or node.map_count > 0:
            last_map_or_goal = now
        if now - last_status_print >= 10.0:
            last_status_print = now
            print(
                "[V8.14][EXPLORE_STATUS] "
                f"elapsed={int(now - started_at)} "
                f"frontier_or_goal={result['frontier_or_goal_count']} "
                f"path={result['path_count']} "
                f"cmd_vel={result['cmd_vel_nonzero_count']} "
                f"odom_distance={result['explore_odom_distance_m']} "
                f"completion_reason={result['explore_completion_reason']}",
                flush=True,
            )
        if node.last_path_time and (not node.last_cmd_time or node.last_cmd_time < node.last_path_time) and now - node.last_path_time > path_no_cmd_timeout:
            result["path_without_cmd_vel_events"] += 1
            events.append([now, "PATH_BUT_NO_CMD_VEL", "clear_costmaps"])
            subprocess.run(["bash", clear_script, "--run-dir", args.run_dir, "--reason", "PATH_BUT_NO_CMD_VEL"], timeout=12, check=False)
            result["costmap_clear_count"] += 1
            node.last_path_time = now
        if node.last_cmd_time and now - node.last_cmd_time > cmd_no_odom_timeout and float(result["explore_odom_distance_m"]) <= last_progress_dist + 0.001:
            result["cmd_vel_without_odom_events"] += 1
            events.append([now, "CMD_VEL_BUT_NO_ODOM_MOTION", "clear_costmaps"])
            subprocess.run(["bash", clear_script, "--run-dir", args.run_dir, "--reason", "CMD_VEL_BUT_NO_ODOM_MOTION"], timeout=12, check=False)
            result["costmap_clear_count"] += 1
            node.last_cmd_time = now
        if result["frontier_or_goal_count"] == 0 and now - last_map_or_goal > 30 and result["explore_profile_switch_count"] == 0:
            result["explore_profile_switch_count"] = 1
            events.append([now, "NO_FRONTIER", "profile_switch_requested"])
        if now - last_map_or_goal > map_stall_timeout:
            result["explore_completion_reason"] = "MAP_STALL"
            result["failure_class"] = "MAP_STALLED"
            break
        if float(result["explore_odom_distance_m"]) >= args.target_distance_m:
            result["explore_completion_reason"] = "TARGET_DISTANCE"
            break
        if first_success and result["path_count"] > 0 and result["cmd_vel_nonzero_count"] > 0 and float(result["explore_odom_distance_m"]) >= 0.20:
            result["explore_completion_reason"] = "FIRST_SUCCESS"
            break
    else:
        result["explore_completion_reason"] = "TIMEOUT"
    proc.terminate()
    try:
        proc.wait(timeout=5)
    except subprocess.TimeoutExpired:
        proc.kill()
    if not (result["path_count"] > 0 and result["cmd_vel_nonzero_count"] > 0 and float(result["explore_odom_distance_m"]) >= 0.10):
        result["fallback_frontier_used"] = "YES"
        fb_json = os.path.join(args.run_dir, "fallback_frontier_driver_v8_14.json")
        fb_md = os.path.join(args.run_dir, "fallback_frontier_driver_v8_14.md")
        fb_csv = os.path.join(args.run_dir, "fallback_frontier_goals_v8_14.csv")
        rc = subprocess.run([
            sys.executable, os.path.join(root, "scripts", "fallback_frontier_nav2_driver_v8_13.py"),
            "--run-dir", args.run_dir, "--base-frame", args.base_frame, "--timeout-sec", "90",
            "--output-json", fb_json, "--output-md", fb_md, "--output-csv", fb_csv
        ], timeout=120, check=False).returncode
        try:
            fb = json.load(open(fb_json, encoding="utf-8"))
            result["fallback_frontier_goal_count"] = fb.get("frontier_cluster_count", 0)
            result["fallback_frontier_success"] = "YES" if fb.get("result") in ("PASS", "PARTIAL") else "NO"
            result["frontier_or_goal_count"] += int(fb.get("frontier_cluster_count", 0) > 0)
            result["path_count"] += 1 if fb.get("path_seen") == "PASS" else 0
            result["cmd_vel_nonzero_count"] += 1 if fb.get("cmd_vel_seen") == "PASS" else 0
            result["explore_odom_distance_m"] = max(float(result["explore_odom_distance_m"]), float(fb.get("odom_distance", 0.0)))
        except Exception:
            pass
        if rc != 0 and result["fallback_frontier_success"] != "YES":
            result["failure_class"] = "FALLBACK_FRONTIER_FAILED"
    dist = float(result["explore_odom_distance_m"])
    if result["frontier_or_goal_count"] > 0 and result["path_count"] > 0 and result["cmd_vel_nonzero_count"] > 0 and dist >= 0.30:
        result["explore_execution_result"] = "PASS"
        result["failure_class"] = "NONE"
    elif result["path_count"] > 0 and result["cmd_vel_nonzero_count"] > 0 and dist >= 0.10:
        result["explore_execution_result"] = "PARTIAL"
        result["failure_class"] = "NONE"
    elif result["path_count"] > 0 and result["cmd_vel_nonzero_count"] == 0:
        result["failure_class"] = "PATH_BUT_NO_CMD_VEL"
    elif result["cmd_vel_nonzero_count"] > 0 and dist < 0.10:
        result["failure_class"] = "CMD_VEL_BUT_NO_ODOM_MOTION"
    elif result["frontier_or_goal_count"] == 0:
        result["failure_class"] = "EXPLORE_NO_FRONTIER"
    write_outputs(args, result, events)
    node.destroy_node()
    rclpy.shutdown()
    return 0 if result["explore_execution_result"] in ("PASS", "PARTIAL") else 10


if __name__ == "__main__":
    sys.exit(main())
