#!/usr/bin/env python3
import json
import math
import os
import sys
import time

import rclpy
from nav_msgs.msg import OccupancyGrid


def load_last_goal(path):
    if not os.path.exists(path):
        return None
    last = None
    with open(path, "r", encoding="utf-8") as handle:
        for line in handle:
            line = line.strip()
            if not line:
                continue
            last = json.loads(line)
    return last


def receive_map(timeout_sec):
    rclpy.init(args=None)
    node = rclpy.create_node("p3_map_goal_safety_check")
    box = {"msg": None}

    def cb(msg):
        box["msg"] = msg

    node.create_subscription(OccupancyGrid, "/map", cb, 10)
    deadline = time.monotonic() + timeout_sec
    try:
        while rclpy.ok() and time.monotonic() < deadline and box["msg"] is None:
            rclpy.spin_once(node, timeout_sec=0.1)
    finally:
        node.destroy_node()
        rclpy.shutdown()
    return box["msg"]


def main():
    goal_log = sys.argv[1] if len(sys.argv) > 1 else "/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/merge_mapping_analysis/p3_ground_explore_readonly/logs/nav2_shadow_goals.jsonl"
    timeout = float(sys.argv[2]) if len(sys.argv) > 2 else 8.0
    goal = load_last_goal(goal_log)
    if goal is None:
        print("goal_safety_check=FAIL")
        print("reason=NO_GOAL_LOG")
        print("goal_in_map=UNKNOWN")
        print("goal_on_occupied_cell=UNKNOWN")
        print("goal_near_frontier=UNKNOWN")
        return 1
    grid = receive_map(timeout)
    if grid is None:
        print("goal_safety_check=PARTIAL")
        print("reason=MAP_TIMEOUT_USING_SHADOW_RECORD_ONLY")
        print(f"goal_in_map={goal.get('goal_in_map', 'UNKNOWN')}")
        print(f"goal_on_occupied_cell={goal.get('goal_on_occupied_cell', 'UNKNOWN')}")
        print("goal_near_frontier=UNKNOWN")
        return 0 if goal.get("goal_in_map") == "YES" and goal.get("goal_on_occupied_cell") == "NO" else 1

    x = float(goal["x"])
    y = float(goal["y"])
    info = grid.info
    res = float(info.resolution)
    ox = float(info.origin.position.x)
    oy = float(info.origin.position.y)
    finite = math.isfinite(x) and math.isfinite(y)
    mx = int(math.floor((x - ox) / res)) if res > 0 and finite else -1
    my = int(math.floor((y - oy) / res)) if res > 0 and finite else -1
    in_map = 0 <= mx < info.width and 0 <= my < info.height
    occupied = "UNKNOWN"
    near_frontier = "UNKNOWN"
    cell_value = None
    if in_map:
        idx = my * info.width + mx
        cell_value = int(grid.data[idx])
        occupied = "YES" if cell_value >= 100 else "NO"
        near_frontier = "NO"
        for dy in range(-2, 3):
            for dx in range(-2, 3):
                nx = mx + dx
                ny = my + dy
                if 0 <= nx < info.width and 0 <= ny < info.height:
                    value = int(grid.data[ny * info.width + nx])
                    if value == -1:
                        near_frontier = "YES"
    result = "PASS" if finite and in_map and occupied == "NO" else "FAIL"
    if near_frontier == "NO" and result == "PASS":
        result = "PARTIAL"
    print(f"goal_safety_check={result}")
    print(f"goal_frame={goal.get('frame_id', 'UNKNOWN')}")
    print(f"goal_x={x}")
    print(f"goal_y={y}")
    print(f"goal_in_map={'YES' if in_map else 'NO'}")
    print(f"goal_on_occupied_cell={occupied}")
    print(f"goal_cell_value={cell_value if cell_value is not None else 'NONE'}")
    print(f"goal_near_frontier={near_frontier}")
    return 0 if result in ("PASS", "PARTIAL") else 1


if __name__ == "__main__":
    sys.exit(main())
