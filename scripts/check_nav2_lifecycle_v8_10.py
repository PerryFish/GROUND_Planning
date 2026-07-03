#!/usr/bin/env python3
import argparse
import json
import os
import re
import sys
import time


CORE_NODES = ["/controller_server", "/planner_server", "/bt_navigator"]
OPTIONAL_NODES = ["/behavior_server", "/waypoint_follower", "/velocity_smoother", "/lifecycle_manager_navigation"]
TOPICS = [
    "/cmd_vel",
    "/plan",
    "/global_costmap/costmap",
    "/local_costmap/costmap",
    "/global_costmap/published_footprint",
    "/local_costmap/published_footprint",
]
COSTMAP_PATTERNS = [
    r"Robot is out of bounds",
    r"Sensor origin",
    r"out of map bounds",
]
TF_PATTERNS = [
    r"Timed out waiting for transform",
    r"Invalid frame ID",
    r"Lookup would require extrapolation",
]
CRITICS_PATTERNS = [r"No critics defined for FollowPath", r"Couldn't load critics", r"Couldn.t load critics"]
BRINGUP_FAIL_PATTERNS = [r"Failed to bring up all requested nodes"]


def norm(name):
    return "/" + name.strip("/")


def write_outputs(args, data):
    with open(args.output_json, "w", encoding="utf-8") as f:
        f.write(json.dumps(data, indent=2, sort_keys=True) + "\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# Nav2 Ready V8.10\n\n")
        for key in [
            "nav2_ready",
            "controller_server_active",
            "planner_server_active",
            "bt_navigator_active",
            "behavior_server_active",
            "waypoint_follower_active",
            "velocity_smoother_active",
            "navigate_to_pose_action",
            "cmd_vel_topic",
            "global_costmap_topic",
            "local_costmap_topic",
            "map_base_tf",
            "odom_base_tf",
            "costmap_out_of_bounds_count",
            "tf_error_count",
            "failure_class",
        ]:
            f.write(f"{key}={data.get(key, 'UNKNOWN')}\n")
        f.write("\n```json\n")
        f.write(json.dumps(data, indent=2, sort_keys=True))
        f.write("\n```\n")
    print(json.dumps(data, sort_keys=True))


def grep_count(path, patterns):
    if not path or not os.path.exists(path):
        return 0
    count = 0
    rx = re.compile("|".join(patterns), re.I)
    try:
        with open(path, encoding="utf-8", errors="ignore") as f:
            for line in f:
                if rx.search(line):
                    count += 1
    except Exception:
        return 0
    return count


def log_has(path, patterns):
    return grep_count(path, patterns) > 0


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--run-dir", default=os.environ.get("GROUND_EXPLORE_RUN_DIR", "/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest"))
    ap.add_argument("--base-frame", default=os.environ.get("NAV2_BASE_FRAME", "base_link"))
    ap.add_argument("--timeout-sec", type=float, default=float(os.environ.get("V8_10_NAV2_READY_TIMEOUT_SEC", "120")))
    ap.add_argument("--output-json", required=True)
    ap.add_argument("--output-md", required=True)
    args = ap.parse_args()
    if os.path.islink(args.run_dir):
        args.run_dir = os.path.realpath(args.run_dir)
    nav2_log = os.path.join(args.run_dir, "logs", "nav2_launch_v8_10.log")
    proc_env = os.path.join(args.run_dir, "nav2_process_v8_10.env")

    result = {
        "nav2_ready": "FAIL",
        "controller_server_active": "FAIL",
        "planner_server_active": "FAIL",
        "bt_navigator_active": "FAIL",
        "behavior_server_active": "FAIL",
        "waypoint_follower_active": "FAIL",
        "velocity_smoother_active": "FAIL",
        "lifecycle_manager_navigation_active": "FAIL",
        "navigate_to_pose_action": "FAIL",
        "cmd_vel_topic": "FAIL",
        "plan_topic": "FAIL",
        "global_costmap_topic": "FAIL",
        "local_costmap_topic": "FAIL",
        "global_footprint_topic": "FAIL",
        "local_footprint_topic": "FAIL",
        "map_base_tf": "FAIL",
        "odom_base_tf": "FAIL",
        "costmap_out_of_bounds_count": 0,
        "tf_error_count": 0,
        "failure_class": "UNKNOWN",
        "ros_domain_id": os.environ.get("ROS_DOMAIN_ID", "UNKNOWN"),
        "ground_explore_ros_domain_id": os.environ.get("GROUND_EXPLORE_ROS_DOMAIN_ID", "UNKNOWN"),
        "nav2_launch_alive": "UNKNOWN",
        "nav2_launch_pid": "NONE",
        "base_frame": args.base_frame,
        "attempted_lifecycle_activation": "NO",
    }
    if os.path.exists(proc_env):
        try:
            for line in open(proc_env, encoding="utf-8"):
                if line.startswith("NAV2_LAUNCH_PID=") or line.startswith("nav2_launch_pid="):
                    result["nav2_launch_pid"] = line.strip().split("=", 1)[1]
        except Exception:
            pass
    if result["nav2_launch_pid"].isdigit():
        result["nav2_launch_alive"] = "YES" if os.path.exists(f"/proc/{result['nav2_launch_pid']}") else "NO"
    if result["nav2_launch_alive"] == "NO":
        result["failure_class"] = "NAV2_LAUNCH_DIED"
        write_outputs(args, result)
        return 10
    if log_has(nav2_log, CRITICS_PATTERNS):
        result["failure_class"] = "NAV2_CONTROLLER_CRITICS_MISSING"
        write_outputs(args, result)
        return 10

    try:
        import rclpy
        from lifecycle_msgs.srv import ChangeState, GetState
        from lifecycle_msgs.msg import Transition
        from nav2_msgs.action import NavigateToPose
        from rclpy.action import ActionClient
        from rclpy.duration import Duration
        from rclpy.node import Node
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        result["failure_class"] = f"IMPORT_FAILED:{exc}"
        write_outputs(args, result)
        return 2

    class ReadyNode(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_10_nav2_ready")
            self.tf_buffer = tf2_ros.Buffer()
            self.tf_listener = tf2_ros.TransformListener(self.tf_buffer, self)
            self.action = ActionClient(self, NavigateToPose, "/navigate_to_pose")

        def lifecycle_state(self, node_name):
            client = self.create_client(GetState, f"{norm(node_name)}/get_state")
            if not client.wait_for_service(timeout_sec=0.5):
                return "missing"
            fut = client.call_async(GetState.Request())
            rclpy.spin_until_future_complete(self, fut, timeout_sec=1.0)
            res = fut.result()
            if res is None:
                return "unknown"
            return str(res.current_state.label or "unknown").lower()

        def change(self, node_name, transition_id):
            client = self.create_client(ChangeState, f"{norm(node_name)}/change_state")
            if not client.wait_for_service(timeout_sec=0.5):
                return False
            req = ChangeState.Request()
            req.transition.id = transition_id
            fut = client.call_async(req)
            rclpy.spin_until_future_complete(self, fut, timeout_sec=1.0)
            res = fut.result()
            return bool(res and res.success)

    rclpy.init(args=None)
    node = ReadyNode()
    activated_once = False
    deadline = time.time() + args.timeout_sec
    states = {}

    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.1)
        if log_has(nav2_log, CRITICS_PATTERNS):
            result["failure_class"] = "NAV2_CONTROLLER_CRITICS_MISSING"
            break
        if log_has(nav2_log, BRINGUP_FAIL_PATTERNS):
            result["failure_class"] = "NAV2_LIFECYCLE_FAIL"
            break
        if result["nav2_launch_pid"].isdigit() and not os.path.exists(f"/proc/{result['nav2_launch_pid']}"):
            result["failure_class"] = "NAV2_CONTROLLER_SERVER_CRASH"
            result["nav2_launch_alive"] = "NO"
            break
        names = {norm(n) for n, _ in node.get_node_names_and_namespaces()}
        states = {}
        for n in CORE_NODES + OPTIONAL_NODES:
            if norm(n) in names or norm(n).strip("/") in {x.strip("/") for x in names}:
                states[n] = node.lifecycle_state(n)
            else:
                states[n] = "missing"
        if not activated_once and any(states.get(n) not in ("active", "missing") for n in CORE_NODES):
            result["attempted_lifecycle_activation"] = "YES"
            for n in CORE_NODES + ["/behavior_server", "/waypoint_follower"]:
                st = states.get(n, "missing")
                if st == "unconfigured":
                    node.change(n, Transition.TRANSITION_CONFIGURE)
                if st in ("inactive", "unconfigured"):
                    node.change(n, Transition.TRANSITION_ACTIVATE)
            activated_once = True

        topic_names = {name for name, _types in node.get_topic_names_and_types()}
        result["cmd_vel_topic"] = "PASS" if "/cmd_vel" in topic_names else "FAIL"
        result["plan_topic"] = "PASS" if "/plan" in topic_names else "FAIL"
        for topic, key in [
            ("/global_costmap/costmap", "global_costmap_topic"),
            ("/local_costmap/costmap", "local_costmap_topic"),
            ("/global_costmap/published_footprint", "global_footprint_topic"),
            ("/local_costmap/published_footprint", "local_footprint_topic"),
        ]:
            if topic in topic_names:
                pubs = node.get_publishers_info_by_topic(topic)
                result[key] = "PASS" if len(pubs) > 0 else "PARTIAL"
            else:
                result[key] = "FAIL"
        if node.action.wait_for_server(timeout_sec=0.2):
            result["navigate_to_pose_action"] = "PASS"
        try:
            node.tf_buffer.lookup_transform("map", args.base_frame, Time(), timeout=Duration(seconds=0.2))
            result["map_base_tf"] = "PASS"
        except Exception:
            result["map_base_tf"] = "FAIL"
        try:
            node.tf_buffer.lookup_transform("odom", args.base_frame, Time(), timeout=Duration(seconds=0.2))
            result["odom_base_tf"] = "PASS"
        except Exception:
            result["odom_base_tf"] = "FAIL"

        for n in CORE_NODES + OPTIONAL_NODES:
            key = n.strip("/") + "_active"
            if states.get(n) == "active":
                result[key] = "PASS"
            elif n in OPTIONAL_NODES and states.get(n) == "missing":
                result[key] = "PARTIAL"
            else:
                result[key] = "FAIL"

        core_ok = all(result[n.strip("/") + "_active"] == "PASS" for n in CORE_NODES)
        action_ok = result["navigate_to_pose_action"] == "PASS"
        tf_ok = result["map_base_tf"] == "PASS" and result["odom_base_tf"] == "PASS"
        topics_ok = result["cmd_vel_topic"] == "PASS" and result["global_costmap_topic"] in ("PASS", "PARTIAL") and result["local_costmap_topic"] in ("PASS", "PARTIAL")
        if core_ok and action_ok and tf_ok and topics_ok:
            break
        time.sleep(0.5)

    result["costmap_out_of_bounds_count"] = grep_count(nav2_log, COSTMAP_PATTERNS)
    result["tf_error_count"] = grep_count(nav2_log, TF_PATTERNS)
    core_ok = all(result[n.strip("/") + "_active"] == "PASS" for n in CORE_NODES)
    action_ok = result["navigate_to_pose_action"] == "PASS"
    tf_ok = result["map_base_tf"] == "PASS" and result["odom_base_tf"] == "PASS"
    costmaps_ok = result["global_costmap_topic"] in ("PASS", "PARTIAL") and result["local_costmap_topic"] in ("PASS", "PARTIAL")
    cmd_ok = result["cmd_vel_topic"] == "PASS"
    fatal_costmap = int(result["costmap_out_of_bounds_count"]) > 0

    if result.get("failure_class") == "NAV2_CONTROLLER_CRITICS_MISSING":
        pass
    elif result.get("failure_class") == "NAV2_CONTROLLER_SERVER_CRASH":
        pass
    elif log_has(nav2_log, CRITICS_PATTERNS):
        result["failure_class"] = "NAV2_CONTROLLER_CRITICS_MISSING"
    elif log_has(nav2_log, BRINGUP_FAIL_PATTERNS):
        result["failure_class"] = "NAV2_LIFECYCLE_FAIL"
    elif not core_ok:
        result["failure_class"] = "NAV2_LIFECYCLE_FAIL"
    elif not action_ok:
        result["failure_class"] = "NAV2_ACTION_MISSING"
    elif not tf_ok:
        result["failure_class"] = "NAV2_BASE_FRAME_TF_FAIL"
    elif not cmd_ok:
        result["failure_class"] = "NAV2_CMD_VEL_MISSING"
    elif not costmaps_ok:
        result["failure_class"] = "NAV2_COSTMAP_MISSING"
    elif fatal_costmap:
        result["failure_class"] = "NAV2_COSTMAP_OUT_OF_BOUNDS"
    else:
        optional_partial = any(result.get(n.strip("/") + "_active") == "PARTIAL" for n in OPTIONAL_NODES)
        costmap_partial = result["global_costmap_topic"] == "PARTIAL" or result["local_costmap_topic"] == "PARTIAL"
        result["nav2_ready"] = "PARTIAL" if optional_partial or costmap_partial else "PASS"
        result["failure_class"] = "NONE"

    node.destroy_node()
    rclpy.shutdown()
    write_outputs(args, result)
    return 0 if result["nav2_ready"] in ("PASS", "PARTIAL") else 10


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception as exc:
        out_json = "/tmp/nav2_ready_v8_10_error.json"
        out_md = "/tmp/nav2_ready_v8_10_error.md"
        if "--output-json" in sys.argv:
            out_json = sys.argv[sys.argv.index("--output-json") + 1]
        if "--output-md" in sys.argv:
            out_md = sys.argv[sys.argv.index("--output-md") + 1]

        class Args:
            output_json = out_json
            output_md = out_md

        write_outputs(Args, {"nav2_ready": "FAIL", "failure_class": f"UNHANDLED_ERROR:{exc}"})
        sys.exit(2)
