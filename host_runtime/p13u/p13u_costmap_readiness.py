#!/usr/bin/env python3
import argparse
import json
import math
from pathlib import Path
import time

import rclpy
from nav_msgs.msg import OccupancyGrid
from rclpy.node import Node
from rclpy.qos import DurabilityPolicy, QoSProfile, ReliabilityPolicy
from tf2_ros import Buffer, TransformListener


def policy_name(value):
    return getattr(value, "name", str(value))


class CostmapReadiness(Node):
    def __init__(self, args):
        super().__init__("p13u_costmap_readiness")
        self.args = args
        self.map_count = 0
        self.costmap = None
        qos = QoSProfile(
            depth=10,
            reliability=ReliabilityPolicy.RELIABLE,
            durability=DurabilityPolicy.TRANSIENT_LOCAL,
        )
        self.create_subscription(OccupancyGrid, args.map_topic, self.map_cb, qos)
        self.create_subscription(OccupancyGrid, args.costmap_topic, self.costmap_cb, qos)
        self.tf_buffer = Buffer()
        self.tf_listener = TransformListener(self.tf_buffer, self)

    def map_cb(self, _message):
        self.map_count += 1

    def costmap_cb(self, message):
        self.costmap = message

    def inspect(self):
        publishers = self.get_publishers_info_by_topic(self.args.map_topic)
        subscribers = self.get_subscriptions_info_by_topic(self.args.map_topic)
        costmap_subscribers = [
            endpoint for endpoint in subscribers
            if endpoint.node_name == "global_costmap" and endpoint.node_namespace == "/p13c/global_costmap"
        ]
        publisher_qos = publishers[0].qos_profile if publishers else None
        subscriber_qos = costmap_subscribers[0].qos_profile if costmap_subscribers else None
        qos_compatible = bool(
            publisher_qos and subscriber_qos
            and policy_name(publisher_qos.reliability) == "RELIABLE"
            and policy_name(publisher_qos.durability) == "TRANSIENT_LOCAL"
            and policy_name(subscriber_qos.durability) == "TRANSIENT_LOCAL"
        )
        result = {
            "global_costmap_active": True,
            "map_message_count": self.map_count,
            "map_publisher_count": len(publishers),
            "global_costmap_subscribed_to_map": bool(costmap_subscribers),
            "map_publisher_reliability": policy_name(publisher_qos.reliability) if publisher_qos else "UNKNOWN",
            "map_publisher_durability": policy_name(publisher_qos.durability) if publisher_qos else "UNKNOWN",
            "map_publisher_history": policy_name(publisher_qos.history) if publisher_qos else "UNKNOWN",
            "map_publisher_depth": int(publisher_qos.depth) if publisher_qos else 0,
            "map_subscriber_reliability": policy_name(subscriber_qos.reliability) if subscriber_qos else "UNKNOWN",
            "map_subscriber_durability": policy_name(subscriber_qos.durability) if subscriber_qos else "UNKNOWN",
            "map_qos_compatible": qos_compatible,
            "static_layer_map_received": self.costmap is not None and self.map_count >= 3,
            "costmap_width": 0,
            "costmap_height": 0,
            "costmap_resolution": 0.0,
            "costmap_frame": "",
            "map_to_base_tf_ready": False,
            "robot_inside_costmap": False,
            "robot_cell_state": "UNAVAILABLE",
            "result": "WAITING",
        }
        if self.costmap is not None:
            info = self.costmap.info
            result.update(
                costmap_width=int(info.width),
                costmap_height=int(info.height),
                costmap_resolution=float(info.resolution),
                costmap_frame=self.costmap.header.frame_id,
            )
            try:
                transform = self.tf_buffer.lookup_transform(
                    self.args.global_frame, self.args.robot_frame, rclpy.time.Time()
                )
                x = float(transform.transform.translation.x)
                y = float(transform.transform.translation.y)
                result.update(map_to_base_tf_ready=True, robot_x=x, robot_y=y)
                cell_x = math.floor((x - info.origin.position.x) / info.resolution)
                cell_y = math.floor((y - info.origin.position.y) / info.resolution)
                inside = 0 <= cell_x < info.width and 0 <= cell_y < info.height
                result.update(robot_inside_costmap=inside, robot_cell_x=cell_x, robot_cell_y=cell_y)
                if inside:
                    value = int(self.costmap.data[cell_y * info.width + cell_x])
                    state = "UNKNOWN" if value < 0 else ("LETHAL" if value >= 99 else "FREE_OR_INFLATED")
                    result.update(robot_cell_value=value, robot_cell_state=state)
            except Exception as exc:
                result["tf_error"] = f"{type(exc).__name__}:{exc}"
        if not result["map_qos_compatible"]:
            result["result"] = "GLOBAL_COSTMAP_QOS_INCOMPATIBLE"
        elif not result["static_layer_map_received"]:
            result["result"] = "GLOBAL_COSTMAP_MAP_NOT_RECEIVED"
        elif result["costmap_width"] <= 0 or result["costmap_height"] <= 0:
            result["result"] = "GLOBAL_COSTMAP_EMPTY"
        elif not result["map_to_base_tf_ready"]:
            result["result"] = "GLOBAL_COSTMAP_TF_FAILURE"
        elif not result["robot_inside_costmap"]:
            result["result"] = "ROBOT_OUTSIDE_GLOBAL_COSTMAP"
        elif result["robot_cell_state"] == "LETHAL":
            result["result"] = "ROBOT_CELL_LETHAL"
        elif abs(result["costmap_resolution"] - 0.20) > 1e-6 or result["costmap_frame"] != "map":
            result["result"] = "GLOBAL_COSTMAP_METADATA_INVALID"
        else:
            result["result"] = "PASS"
        return result


def write_outputs(output_dir, result):
    output_dir.mkdir(parents=True, exist_ok=True)
    (output_dir / "global_costmap_metadata.json").write_text(json.dumps({
        key: result[key] for key in ("costmap_width", "costmap_height", "costmap_resolution", "costmap_frame")
    }, indent=2), encoding="utf-8")
    (output_dir / "robot_costmap_cell.json").write_text(json.dumps({
        key: value for key, value in result.items() if key.startswith("robot_") or key == "map_to_base_tf_ready"
    }, indent=2, sort_keys=True), encoding="utf-8")
    (output_dir / "map_qos_contract.env").write_text("".join(
        f"{key}={result[key]}\n" for key in (
            "map_publisher_count", "map_publisher_reliability", "map_publisher_durability",
            "map_publisher_history", "map_publisher_depth", "map_subscriber_reliability",
            "map_subscriber_durability", "map_qos_compatible",
        )
    ), encoding="ascii")
    (output_dir / "costmap_readiness.env").write_text("".join(
        f"{key}={value}\n" for key, value in result.items() if not isinstance(value, (dict, list))
    ), encoding="ascii")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--map-topic", default="/map")
    parser.add_argument("--costmap-topic", default="/p13c/global_costmap/costmap")
    parser.add_argument("--global-frame", default="map")
    parser.add_argument("--robot-frame", default="base_footprint")
    parser.add_argument("--timeout", type=float, default=45.0)
    parser.add_argument("--output-dir", required=True)
    args = parser.parse_args()
    rclpy.init()
    node = CostmapReadiness(args)
    deadline = time.monotonic() + args.timeout
    result = {"result": "GLOBAL_COSTMAP_MAP_NOT_RECEIVED"}
    try:
        while rclpy.ok() and time.monotonic() < deadline:
            rclpy.spin_once(node, timeout_sec=0.2)
            result = node.inspect()
            if result["result"] == "PASS":
                break
        write_outputs(Path(args.output_dir), result)
        print(json.dumps(result, indent=2, sort_keys=True))
        raise SystemExit(0 if result["result"] == "PASS" else 76)
    finally:
        node.destroy_node()
        if rclpy.ok():
            rclpy.shutdown()


if __name__ == "__main__":
    main()
