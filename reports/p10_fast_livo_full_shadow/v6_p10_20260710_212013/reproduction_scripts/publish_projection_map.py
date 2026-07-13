#!/usr/bin/env python3
import argparse
from pathlib import Path

import numpy as np
import rclpy
import yaml
from geometry_msgs.msg import Pose
from nav_msgs.msg import OccupancyGrid
from rclpy.node import Node


def load_pgm(path: Path):
    with open(path, "rb") as f:
        assert f.readline().strip() == b"P5"
        line = f.readline()
        while line.startswith(b"#"):
            line = f.readline()
        w, h = [int(x) for x in line.split()]
        maxval = int(f.readline())
        if maxval != 255:
            raise RuntimeError(f"unsupported maxval {maxval}")
        data = np.frombuffer(f.read(), dtype=np.uint8).reshape((h, w))
    return np.flipud(data)


class MapPublisher(Node):
    def __init__(self, map_yaml: Path, topic: str, frame_id: str):
        super().__init__("p10_projection_map_publisher")
        info = yaml.safe_load(map_yaml.read_text())
        img = load_pgm(map_yaml.parent / info["image"])
        grid = np.full(img.shape, -1, dtype=np.int8)
        grid[img >= 250] = 0
        grid[img <= 10] = 100
        msg = OccupancyGrid()
        msg.header.frame_id = frame_id
        msg.info.resolution = float(info["resolution"])
        msg.info.width = int(grid.shape[1])
        msg.info.height = int(grid.shape[0])
        msg.info.origin = Pose()
        msg.info.origin.position.x = float(info["origin"][0])
        msg.info.origin.position.y = float(info["origin"][1])
        msg.info.origin.orientation.w = 1.0
        msg.data = grid.reshape(-1).astype(int).tolist()
        self.msg = msg
        self.pub = self.create_publisher(OccupancyGrid, topic, 10)
        self.timer = self.create_timer(0.5, self.publish_map)

    def publish_map(self):
        self.msg.header.stamp = self.get_clock().now().to_msg()
        self.pub.publish(self.msg)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--map-yaml", required=True)
    parser.add_argument("--topic", default="/map")
    parser.add_argument("--frame-id", default="map")
    args = parser.parse_args()
    rclpy.init()
    node = MapPublisher(Path(args.map_yaml), args.topic, args.frame_id)
    try:
        rclpy.spin(node)
    finally:
        node.destroy_node()
        rclpy.shutdown()


if __name__ == "__main__":
    main()
