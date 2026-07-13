#!/usr/bin/env python3
import sys
import rclpy


def main():
    # P4C is intentionally not auto-run in the default P4B planner-only validation.
    rclpy.init()
    rclpy.shutdown()
    return 0


if __name__ == "__main__":
    sys.exit(main())
