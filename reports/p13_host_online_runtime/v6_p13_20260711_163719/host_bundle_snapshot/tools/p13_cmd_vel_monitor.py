#!/usr/bin/env python3
import argparse
import csv
import json
from pathlib import Path

import rclpy
from geometry_msgs.msg import Twist
from rclpy.node import Node


class CmdVelMonitor(Node):
    def __init__(self, args):
        super().__init__("p13_cmd_vel_monitor")
        self.args = args
        self.rows = []
        self.nonzero = 0
        self.create_timer(args.duration, self.stop)
        for topic in args.topics:
            self.create_subscription(Twist, topic, lambda msg, t=topic: self.cb(t, msg), 10)

    def cb(self, topic, msg):
        nz = abs(msg.linear.x) > 1e-6 or abs(msg.linear.y) > 1e-6 or abs(msg.angular.z) > 1e-6
        if nz:
            self.nonzero += 1
        self.rows.append([topic, self.get_clock().now().nanoseconds / 1e9, msg.linear.x, msg.linear.y, msg.angular.z, int(nz)])

    def stop(self):
        raise SystemExit

    def write(self):
        Path(self.args.csv).parent.mkdir(parents=True, exist_ok=True)
        with open(self.args.csv, "w", newline="") as f:
            w = csv.writer(f); w.writerow(["topic", "stamp", "linear_x", "linear_y", "angular_z", "nonzero"]); w.writerows(self.rows)
        with open(self.args.json, "w") as f:
            json.dump({"nonzero_cmd_vel_total_count": self.nonzero, "message_count": len(self.rows)}, f, indent=2)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--duration", type=float, default=999999.0)
    p.add_argument("--csv", required=True)
    p.add_argument("--json", required=True)
    p.add_argument("--topics", nargs="+", default=["/cmd_vel", "/cmd_vel_nav", "/cmd_vel_smoothed", "/cmd_vel_safe"])
    args = p.parse_args()
    rclpy.init()
    node = CmdVelMonitor(args)
    try:
        rclpy.spin(node)
    except (KeyboardInterrupt, SystemExit):
        pass
    finally:
        node.write()
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
