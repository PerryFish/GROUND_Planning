#!/usr/bin/env python3
import argparse
import json
import os
import re
import sys
import time


CORE = ["/controller_server", "/planner_server", "/bt_navigator"]


def write(args, data):
    with open(args.output_json, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, sort_keys=True)
        f.write("\n")
    with open(args.output_md, "w", encoding="utf-8") as f:
        f.write("# Nav2 Observe Only Ready V8.11\n\n")
        for k, v in data.items():
            if not isinstance(v, (dict, list)):
                f.write(f"{k}={v}\n")
        f.write("\n```json\n")
        f.write(json.dumps(data, indent=2, sort_keys=True))
        f.write("\n```\n")
    print(json.dumps(data, sort_keys=True))


def log_text(path):
    try:
        return open(path, encoding="utf-8", errors="ignore").read()
    except Exception:
        return ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--run-dir", required=True)
    ap.add_argument("--base-frame", required=True)
    ap.add_argument("--timeout-sec", type=float, default=90.0)
    ap.add_argument("--nav2-log", required=True)
    ap.add_argument("--output-json", required=True)
    ap.add_argument("--output-md", required=True)
    args = ap.parse_args()
    result = {
        "nav2_ready": "FAIL",
        "checker_mode": "OBSERVE_ONLY",
        "manual_lifecycle_transition_attempted": "NO",
        "controller_server_state": "unknown",
        "planner_server_state": "unknown",
        "bt_navigator_state": "unknown",
        "controller_server_active": "FAIL",
        "planner_server_active": "FAIL",
        "bt_navigator_active": "FAIL",
        "navigate_to_pose_action": "FAIL",
        "cmd_vel_topic": "FAIL",
        "global_costmap_topic": "FAIL",
        "local_costmap_topic": "FAIL",
        "map_base_tf": "FAIL",
        "odom_base_tf": "FAIL",
        "failure_class": "UNKNOWN",
    }
    proc_env = os.path.join(args.run_dir, "nav2_process_v8_11.env")
    pid = "NONE"
    if os.path.exists(proc_env):
        for line in open(proc_env, encoding="utf-8", errors="ignore"):
            if line.startswith("NAV2_LAUNCH_PID="):
                pid = line.strip().split("=", 1)[1]
    if pid.isdigit() and not os.path.exists(f"/proc/{pid}"):
        result["failure_class"] = "NAV2_LAUNCH_DIED"
        write(args, result)
        return 10
    try:
        import rclpy
        from lifecycle_msgs.srv import GetState
        from nav2_msgs.action import NavigateToPose
        from rclpy.action import ActionClient
        from rclpy.duration import Duration
        from rclpy.node import Node
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        result["failure_class"] = f"IMPORT_FAILED:{exc}"
        write(args, result)
        return 2

    class N(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_11_nav2_observe_only")
            self.buffer = tf2_ros.Buffer()
            self.listener = tf2_ros.TransformListener(self.buffer, self)
            self.action = ActionClient(self, NavigateToPose, "/navigate_to_pose")
        def state(self, node_name):
            client = self.create_client(GetState, f"{node_name}/get_state")
            if not client.wait_for_service(timeout_sec=0.3):
                return "missing"
            fut = client.call_async(GetState.Request())
            rclpy.spin_until_future_complete(self, fut, timeout_sec=0.8)
            res = fut.result()
            return (res.current_state.label or "unknown").lower() if res else "unknown"

    rclpy.init(args=None)
    node = N()
    deadline = time.time() + args.timeout_sec
    conflict_re = re.compile(r"No transition matching 1 found for current state active|Failed to change state for node: bt_navigator", re.I)
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.1)
        txt = log_text(args.nav2_log)
        if conflict_re.search(txt):
            result["failure_class"] = "BT_NAVIGATOR_ALREADY_ACTIVE_CONFLICT"
            break
        states = {n: node.state(n) for n in CORE}
        result["controller_server_state"] = states["/controller_server"]
        result["planner_server_state"] = states["/planner_server"]
        result["bt_navigator_state"] = states["/bt_navigator"]
        result["controller_server_active"] = "PASS" if states["/controller_server"] == "active" else "FAIL"
        result["planner_server_active"] = "PASS" if states["/planner_server"] == "active" else "FAIL"
        result["bt_navigator_active"] = "PASS" if states["/bt_navigator"] == "active" else "FAIL"
        topics = {n for n, _ in node.get_topic_names_and_types()}
        result["cmd_vel_topic"] = "PASS" if "/cmd_vel" in topics else "FAIL"
        result["global_costmap_topic"] = "PASS" if "/global_costmap/costmap" in topics else "FAIL"
        result["local_costmap_topic"] = "PASS" if "/local_costmap/costmap" in topics else "FAIL"
        result["navigate_to_pose_action"] = "PASS" if node.action.wait_for_server(timeout_sec=0.2) else "FAIL"
        for parent, key in [("map", "map_base_tf"), ("odom", "odom_base_tf")]:
            try:
                node.buffer.lookup_transform(parent, args.base_frame, Time(), timeout=Duration(seconds=0.2))
                result[key] = "PASS"
            except Exception:
                result[key] = "FAIL"
        core_ok = all(result[k] == "PASS" for k in ["controller_server_active", "planner_server_active", "bt_navigator_active", "navigate_to_pose_action", "cmd_vel_topic", "map_base_tf", "odom_base_tf"])
        cost_ok = result["global_costmap_topic"] == "PASS" and result["local_costmap_topic"] == "PASS"
        if core_ok and cost_ok:
            result["nav2_ready"] = "PASS"
            result["failure_class"] = "NONE"
            break
        time.sleep(0.5)
    if result["nav2_ready"] != "PASS" and result["failure_class"] == "UNKNOWN":
        txt = log_text(args.nav2_log)
        if "Failed to bring up all requested nodes" in txt:
            result["failure_class"] = "NAV2_LIFECYCLE_MANAGER_FAILED"
        elif result["controller_server_active"] != "PASS":
            result["failure_class"] = "NAV2_CONTROLLER_INACTIVE"
        elif result["planner_server_active"] != "PASS":
            result["failure_class"] = "NAV2_PLANNER_INACTIVE"
        elif result["bt_navigator_active"] != "PASS":
            result["failure_class"] = "NAV2_BT_INACTIVE"
        elif result["navigate_to_pose_action"] != "PASS":
            result["failure_class"] = "NAV2_ACTION_MISSING"
        elif result["map_base_tf"] != "PASS" or result["odom_base_tf"] != "PASS":
            result["failure_class"] = "NAV2_TF_FAIL"
        else:
            result["nav2_ready"] = "PARTIAL"
            result["failure_class"] = "NONE"
    node.destroy_node()
    rclpy.shutdown()
    write(args, result)
    return 0 if result["nav2_ready"] in ("PASS", "PARTIAL") else 10


if __name__ == "__main__":
    sys.exit(main())
