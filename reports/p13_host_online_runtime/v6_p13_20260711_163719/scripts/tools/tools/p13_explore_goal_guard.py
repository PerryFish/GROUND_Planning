#!/usr/bin/env python3
import argparse
import json
import time
from pathlib import Path

import rclpy
from nav2_msgs.action import ComputePathToPose, NavigateToPose
from rclpy.action import ActionClient, ActionServer, GoalResponse, CancelResponse
from rclpy.node import Node


class ExploreGoalGuard(Node):
    def __init__(self, args):
        super().__init__("p13_explore_goal_guard")
        self.args = args
        self.rows = []
        self.compute = ActionClient(self, ComputePathToPose, args.compute_action)
        self.server = ActionServer(self, NavigateToPose, args.navigate_action, self.execute_cb, goal_callback=self.goal_cb, cancel_callback=self.cancel_cb)

    def goal_cb(self, goal_request):
        self.rows.append({"event": "raw_goal", "x": goal_request.pose.pose.position.x, "y": goal_request.pose.pose.position.y, "stamp": self.get_clock().now().nanoseconds / 1e9})
        return GoalResponse.ACCEPT

    def cancel_cb(self, _goal_handle):
        return CancelResponse.ACCEPT

    def execute_cb(self, goal_handle):
        goal_pose = goal_handle.request.pose
        compute_goal = ComputePathToPose.Goal()
        compute_goal.goal = goal_pose
        compute_goal.planner_id = "GridBased"
        compute_goal.use_start = False
        t0 = time.time()
        self.compute.wait_for_server(timeout_sec=self.args.planner_timeout)
        future = self.compute.send_goal_async(compute_goal)
        rclpy.spin_until_future_complete(self, future, timeout_sec=self.args.planner_timeout)
        gh = future.result()
        plannable = False
        pose_count = 0
        if gh and gh.accepted:
            rf = gh.get_result_async()
            rclpy.spin_until_future_complete(self, rf, timeout_sec=self.args.planner_timeout)
            res = rf.result()
            if res:
                pose_count = len(res.result.path.poses)
                plannable = pose_count > 0
        hold = self.args.hold_sec if plannable else 0.0
        if hold:
            time.sleep(hold)
        self.rows.append({"event": "forwarded_goal", "x": goal_pose.pose.position.x, "y": goal_pose.pose.position.y, "plannable": plannable, "path_pose_count": pose_count, "hold_time_sec": hold, "latency_sec": time.time()-t0})
        result = NavigateToPose.Result()
        goal_handle.succeed()
        return result

    def write(self):
        Path(self.args.results_json).parent.mkdir(parents=True, exist_ok=True)
        forwarded = [r for r in self.rows if r.get("event") == "forwarded_goal"]
        raw = [r for r in self.rows if r.get("event") == "raw_goal"]
        out = {"raw_goal_count": len(raw), "raw_distinct_goal_count": len({(round(r["x"], 2), round(r["y"], 2)) for r in raw}), "forwarded_goal_count": len(forwarded), "forwarded_plannable_ratio": sum(1 for r in forwarded if r.get("plannable")) / len(forwarded) if forwarded else 0.0, "rows": self.rows}
        json.dump(out, open(self.args.results_json, "w"), indent=2, sort_keys=True)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--navigate-action", default="/navigate_to_pose")
    p.add_argument("--compute-action", default="/compute_path_to_pose")
    p.add_argument("--planner-timeout", type=float, default=30.0)
    p.add_argument("--hold-sec", type=float, default=5.0)
    p.add_argument("--duration", type=float, default=120.0)
    p.add_argument("--results-json", required=True)
    args = p.parse_args()
    rclpy.init()
    node = ExploreGoalGuard(args)
    deadline = time.time() + args.duration
    try:
        while rclpy.ok() and time.time() < deadline:
            rclpy.spin_once(node, timeout_sec=0.2)
    except KeyboardInterrupt:
        pass
    finally:
        node.write(); node.destroy_node(); rclpy.shutdown()


if __name__ == "__main__":
    main()
