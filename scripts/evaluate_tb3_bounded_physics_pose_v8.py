#!/usr/bin/env python3
import argparse
import json
import math
import sys
import time


def fail_json(args, reason, out_path=None):
    data = {
        "candidate_index": getattr(args, "candidate_index", -1),
        "requested_pose": {
            "x": getattr(args, "x", None),
            "y": getattr(args, "y", None),
            "z": getattr(args, "z", None),
            "yaw": getattr(args, "yaw", None),
        },
        "bounds": {
            "x_min": getattr(args, "x_min", None),
            "x_max": getattr(args, "x_max", None),
            "y_min": getattr(args, "y_min", None),
            "y_max": getattr(args, "y_max", None),
        },
        "inside_bounds": "FAIL",
        "status": "FAIL",
        "failure_reasons": [reason],
        "entity_state": {"available": "FAIL"},
        "odom": {"received": "FAIL"},
        "imu": {"received": "FAIL"},
        "scan": {"received": "FAIL", "valid_count": 0},
        "tf": {"tf_odom_base_ready": "FAIL", "tf_base_static_ready": "FAIL"},
        "physics_stable": "FAIL",
        "selected_robot_base_frame": "NONE",
        "safe_pose": False,
    }
    text = json.dumps(data, ensure_ascii=False, sort_keys=True)
    if out_path:
        with open(out_path, "w", encoding="utf-8") as f:
            f.write(text + "\n")
    print(text)
    return 10


def quat_to_rpy_deg(q):
    x = float(q.x)
    y = float(q.y)
    z = float(q.z)
    w = float(q.w)
    sinr = 2.0 * (w * x + y * z)
    cosr = 1.0 - 2.0 * (x * x + y * y)
    roll = math.atan2(sinr, cosr)
    sinp = 2.0 * (w * y - z * x)
    sinp = max(-1.0, min(1.0, sinp))
    pitch = math.asin(sinp)
    siny = 2.0 * (w * z + x * y)
    cosy = 1.0 - 2.0 * (y * y + z * z)
    yaw = math.atan2(siny, cosy)
    return math.degrees(roll), math.degrees(pitch), math.degrees(yaw)


def finite(v):
    try:
        return math.isfinite(float(v))
    except Exception:
        return False


def pose_dict(pose):
    roll, pitch, yaw = quat_to_rpy_deg(pose.orientation)
    return {
        "x": float(pose.position.x),
        "y": float(pose.position.y),
        "z": float(pose.position.z),
        "roll_deg": roll,
        "pitch_deg": pitch,
        "yaw_deg": yaw,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--candidate-index", type=int, required=True)
    parser.add_argument("--x", type=float, required=True)
    parser.add_argument("--y", type=float, required=True)
    parser.add_argument("--z", type=float, required=True)
    parser.add_argument("--yaw", type=float, required=True)
    parser.add_argument("--x-min", type=float, required=True)
    parser.add_argument("--x-max", type=float, required=True)
    parser.add_argument("--y-min", type=float, required=True)
    parser.add_argument("--y-max", type=float, required=True)
    parser.add_argument("--robot-name", default="turtlebot3_waffle")
    parser.add_argument("--timeout-sec", type=float, default=12.0)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    try:
        import rclpy
        from rclpy.node import Node
        from sensor_msgs.msg import LaserScan, Imu, JointState
        from nav_msgs.msg import Odometry
        from gazebo_msgs.msg import ModelStates
        from gazebo_msgs.srv import GetEntityState, GetModelState
        import tf2_ros
    except Exception as exc:
        return fail_json(args, "IMPORT_FAILED:%s" % exc, args.output)

    class EvalNode(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_pose_eval")
            self.scan = None
            self.odom = None
            self.imu = None
            self.joint = None
            self.model_states = None
            self.create_subscription(LaserScan, "/scan", self.on_scan, 10)
            self.create_subscription(Odometry, "/odom", self.on_odom, 10)
            self.create_subscription(Imu, "/imu", self.on_imu, 10)
            self.create_subscription(JointState, "/joint_states", self.on_joint, 10)
            self.create_subscription(ModelStates, "/model_states", self.on_model_states, 10)
            self.create_subscription(ModelStates, "/gazebo/model_states", self.on_model_states, 10)
            self.tf_buffer = tf2_ros.Buffer()
            self.tf_listener = tf2_ros.TransformListener(self.tf_buffer, self)

        def on_scan(self, msg):
            self.scan = msg

        def on_odom(self, msg):
            self.odom = msg

        def on_imu(self, msg):
            self.imu = msg

        def on_joint(self, msg):
            self.joint = msg

        def on_model_states(self, msg):
            self.model_states = msg

    rclpy.init(args=None)
    node = EvalNode()
    deadline = time.time() + args.timeout_sec
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.2)
        if node.scan is not None and node.odom is not None:
            break
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.2)

    reasons = []
    inside_bounds = "PASS" if (args.x_min <= args.x <= args.x_max and args.y_min <= args.y <= args.y_max) else "FAIL"
    if inside_bounds != "PASS":
        reasons.append("REQUESTED_POSE_OUTSIDE_BOUNDS")

    entity_state = {"available": "FAIL"}
    entity_pose = None
    for service_name in ["/get_entity_state", "/gazebo/get_entity_state"]:
        if service_name in [s[0] for s in node.get_service_names_and_types()]:
            client = node.create_client(GetEntityState, service_name)
            if client.wait_for_service(timeout_sec=1.0):
                req = GetEntityState.Request()
                req.name = args.robot_name
                req.reference_frame = "world"
                fut = client.call_async(req)
                rclpy.spin_until_future_complete(node, fut, timeout_sec=2.0)
                res = fut.result()
                if res is not None and bool(res.success):
                    entity_pose = res.state.pose
                    entity_state = {"available": "PASS", "source": service_name}
                    break
    if entity_pose is None:
        for service_name in ["/get_model_state", "/gazebo/get_model_state"]:
            if service_name in [s[0] for s in node.get_service_names_and_types()]:
                client = node.create_client(GetModelState, service_name)
                if client.wait_for_service(timeout_sec=1.0):
                    req = GetModelState.Request()
                    req.model_name = args.robot_name
                    req.relative_entity_name = "world"
                    fut = client.call_async(req)
                    rclpy.spin_until_future_complete(node, fut, timeout_sec=2.0)
                    res = fut.result()
                    if res is not None and bool(res.success):
                        entity_pose = res.pose
                        entity_state = {"available": "PASS", "source": service_name}
                        break
    if entity_pose is None and node.model_states is not None and args.robot_name in list(node.model_states.name):
        idx = list(node.model_states.name).index(args.robot_name)
        entity_pose = node.model_states.pose[idx]
        entity_state = {"available": "PASS", "source": "/model_states"}
    if entity_pose is not None:
        entity_state.update(pose_dict(entity_pose))
    else:
        reasons.append("ENTITY_STATE_UNAVAILABLE")

    odom = {"received": "FAIL"}
    if node.odom is not None:
        odom_pose = pose_dict(node.odom.pose.pose)
        odom.update(odom_pose)
        odom["received"] = "PASS"
        odom["pose_finite"] = "PASS" if all(finite(odom_pose[k]) for k in ["x", "y", "z", "roll_deg", "pitch_deg"]) else "FAIL"
        odom["close_to_spawn"] = "PASS" if (abs(odom_pose["x"] - args.x) <= 0.75 and abs(odom_pose["y"] - args.y) <= 0.75) else "FAIL"
    else:
        reasons.append("ODOM_NOT_RECEIVED")

    imu = {"received": "FAIL"}
    if node.imu is not None:
        r, p, y = quat_to_rpy_deg(node.imu.orientation)
        imu.update({"received": "PASS", "roll_deg": r, "pitch_deg": p, "yaw_deg": y})

    scan = {"received": "FAIL", "valid_count": 0, "min": "UNKNOWN", "mean": "UNKNOWN", "max": "UNKNOWN"}
    if node.scan is not None:
        vals = [float(v) for v in node.scan.ranges if finite(v) and float(v) > 0.0]
        scan["received"] = "PASS"
        scan["valid_count"] = len(vals)
        if vals:
            scan["min"] = min(vals)
            scan["mean"] = sum(vals) / len(vals)
            scan["max"] = max(vals)
    else:
        reasons.append("SCAN_NOT_RECEIVED")

    tf = {"tf_odom_base_ready": "FAIL", "tf_base_static_ready": "FAIL"}
    selected = "NONE"
    for base in ["base_footprint", "base_link", "base_scan"]:
        try:
            trans = node.tf_buffer.lookup_transform("odom", base, rclpy.time.Time(), timeout=rclpy.duration.Duration(seconds=2.0))
            x = trans.transform.translation.x
            y = trans.transform.translation.y
            if finite(x) and finite(y) and abs(x) < 50 and abs(y) < 50:
                tf["tf_odom_base_ready"] = "PASS"
                tf["odom_base_frame"] = base
                selected = base
                break
            reasons.append("TF_ODOM_BASE_ABNORMAL_%s" % base)
        except Exception:
            pass
    for parent, child in [("base_footprint", "base_link"), ("base_link", "base_scan")]:
        try:
            node.tf_buffer.lookup_transform(parent, child, rclpy.time.Time(), timeout=rclpy.duration.Duration(seconds=2.0))
            tf["tf_base_static_ready"] = "PASS"
            break
        except Exception:
            pass
    try:
        map_odom = node.tf_buffer.lookup_transform("map", "odom", rclpy.time.Time(), timeout=rclpy.duration.Duration(seconds=0.5))
        tr = map_odom.transform.translation
        rr, pp, yy = quat_to_rpy_deg(map_odom.transform.rotation)
        tf["map_odom_present_before_slam"] = "YES"
        tf["map_odom_z"] = tr.z
        tf["map_odom_roll_deg"] = rr
        tf["map_odom_pitch_deg"] = pp
        if abs(tr.z) > 0.25 or abs(rr) > 5 or abs(pp) > 5:
            reasons.append("MAP_ODOM_ABNORMAL_BEFORE_SLAM")
    except Exception:
        tf["map_odom_present_before_slam"] = "NO"

    if node.scan is None or scan["valid_count"] < 50:
        reasons.append("SCAN_INVALID_OR_TOO_SPARSE")
    if node.odom is not None:
        if odom.get("pose_finite") != "PASS":
            reasons.append("ODOM_POSE_NOT_FINITE")
        if odom.get("close_to_spawn") != "PASS":
            reasons.append("ODOM_NOT_CLOSE_TO_SPAWN")
        if not (args.x_min <= odom.get("x", 9999) <= args.x_max and args.y_min <= odom.get("y", 9999) <= args.y_max):
            reasons.append("ODOM_OUTSIDE_BOUNDS")
        if abs(odom.get("roll_deg", 999)) > 8 or abs(odom.get("pitch_deg", 999)) > 8:
            reasons.append("ODOM_ROLL_PITCH_UNSTABLE")
    if entity_pose is not None:
        if not (0.0 <= entity_state.get("z", 999) <= 0.25):
            reasons.append("ENTITY_Z_UNSTABLE")
        if abs(entity_state.get("roll_deg", 999)) > 5 or abs(entity_state.get("pitch_deg", 999)) > 5:
            reasons.append("ENTITY_ROLL_PITCH_UNSTABLE")
    if imu.get("received") == "PASS" and (abs(imu.get("roll_deg", 999)) > 8 or abs(imu.get("pitch_deg", 999)) > 8):
        reasons.append("IMU_ROLL_PITCH_UNSTABLE")
    if tf["tf_odom_base_ready"] != "PASS":
        reasons.append("TF_ODOM_BASE_NOT_READY")
    if tf["tf_base_static_ready"] != "PASS":
        reasons.append("TF_BASE_STATIC_NOT_READY")

    # Deduplicate while preserving order.
    dedup = []
    for r in reasons:
        if r not in dedup:
            dedup.append(r)
    reasons = dedup

    status = "PASS" if not reasons else "FAIL"
    data = {
        "candidate_index": args.candidate_index,
        "requested_pose": {"x": args.x, "y": args.y, "z": args.z, "yaw": args.yaw},
        "bounds": {"x_min": args.x_min, "x_max": args.x_max, "y_min": args.y_min, "y_max": args.y_max},
        "inside_bounds": inside_bounds,
        "status": status,
        "failure_reasons": reasons,
        "entity_state": entity_state,
        "odom": odom,
        "imu": imu,
        "scan": scan,
        "tf": tf,
        "physics_stable": "PASS" if status == "PASS" else "FAIL",
        "selected_robot_base_frame": selected,
        "safe_pose": status == "PASS",
    }
    with open(args.output, "w", encoding="utf-8") as f:
        f.write(json.dumps(data, ensure_ascii=False, sort_keys=True) + "\n")
    print(json.dumps(data, ensure_ascii=False, sort_keys=True))
    node.destroy_node()
    rclpy.shutdown()
    return 0 if status == "PASS" else 10


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception as exc:
        class Args:
            candidate_index = -1
            x = y = z = yaw = None
            x_min = x_max = y_min = y_max = None
            output = "/tmp/evaluate_tb3_bounded_physics_pose_v8_error.json"
        sys.exit(fail_json(Args(), "UNHANDLED_ERROR:%s" % exc, Args.output))
