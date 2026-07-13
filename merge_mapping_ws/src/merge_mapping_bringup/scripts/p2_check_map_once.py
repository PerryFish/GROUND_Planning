#!/usr/bin/env python3
import sys
import time
from collections import Counter

import rclpy
from nav_msgs.msg import OccupancyGrid


class MapChecker:
    def __init__(self, topic):
        self.topic = topic
        self.msg = None
        self.node = rclpy.create_node("p2_check_map_once")
        self.sub = self.node.create_subscription(OccupancyGrid, topic, self.cb, 10)

    def cb(self, msg):
        self.msg = msg

    def wait(self, timeout_sec):
        end = time.time() + timeout_sec
        while time.time() < end and self.msg is None:
            rclpy.spin_once(self.node, timeout_sec=0.1)
        return self.msg


def main():
    topic = sys.argv[1] if len(sys.argv) > 1 else "/map"
    timeout_sec = float(sys.argv[2]) if len(sys.argv) > 2 else 6.0
    rclpy.init()
    checker = MapChecker(topic)
    msg = checker.wait(timeout_sec)
    if msg is None:
        print(f"{topic}: NO_DATA")
        rclpy.shutdown()
        return 2
    counts = Counter(msg.data)
    total = len(msg.data)
    unknown = counts.get(-1, 0)
    free = counts.get(0, 0)
    occupied = counts.get(100, 0)
    print(f"topic={topic}")
    print(f"frame_id={msg.header.frame_id}")
    print(f"resolution={msg.info.resolution}")
    print(f"width={msg.info.width}")
    print(f"height={msg.info.height}")
    print(f"total={total}")
    print(f"unknown={unknown}")
    print(f"free={free}")
    print(f"occupied={occupied}")
    print(f"unknown_ratio={unknown / total if total else 0.0:.6f}")
    print(f"free_ratio={free / total if total else 0.0:.6f}")
    print(f"occupied_ratio={occupied / total if total else 0.0:.6f}")
    valid = (
        msg.header.frame_id == "map"
        and msg.info.resolution > 0.0
        and msg.info.width > 0
        and msg.info.height > 0
        and unknown > 0
        and free > 0
        and occupied > 0
        and unknown < total
        and free < total
        and occupied < total
    )
    print(f"derived_2d_map_valid={'YES' if valid else 'NO'}")
    rclpy.shutdown()
    return 0 if valid else 1


if __name__ == "__main__":
    raise SystemExit(main())
