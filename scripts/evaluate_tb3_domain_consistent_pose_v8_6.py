#!/usr/bin/env python3
import argparse
import json
import math
import os
import sys
import time


def q_to_rpy_deg(q):
    x, y, z, w = float(q.x), float(q.y), float(q.z), float(q.w)
    roll = math.atan2(2 * (w * x + y * z), 1 - 2 * (x * x + y * y))
    sinp = max(-1.0, min(1.0, 2 * (w * y - z * x)))
    pitch = math.asin(sinp)
    yaw = math.atan2(2 * (w * z + x * y), 1 - 2 * (y * y + z * z))
    return math.degrees(roll), math.degrees(pitch), math.degrees(yaw)


def finite(v):
    try:
        return math.isfinite(float(v))
    except Exception:
        return False


def pose_to_dict(pose):
    r, p, y = q_to_rpy_deg(pose.orientation)
    return {
        "x": float(pose.position.x),
        "y": float(pose.position.y),
        "z": float(pose.position.z),
        "roll_deg": r,
        "pitch_deg": p,
        "yaw_deg": y,
    }


def fail_payload(args, reason):
    return {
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
        "status": "FAIL",
        "physics_pass_mode": "FAIL",
        "ros_domain_id": os.environ.get("ROS_DOMAIN_ID", "UNKNOWN"),
        "ground_explore_ros_domain_id": os.environ.get("GROUND_EXPLORE_ROS_DOMAIN_ID", "UNKNOWN"),
        "domain_contract": "PASS" if os.environ.get("ROS_DOMAIN_ID", "") == os.environ.get("GROUND_EXPLORE_ROS_DOMAIN_ID", "") and os.environ.get("ROS_DOMAIN_ID", "") else "FAIL",
        "entity_state_required": "NO",
        "entity_state": {"available": "FAIL"},
        "odom": {"received": "FAIL"},
        "imu": {"received": "FAIL"},
        "scan": {"received": "FAIL", "valid_count": 0},
        "joint_states": {"received": "FAIL"},
        "tf": {"tf_odom_base_ready": "FAIL", "tf_base_static_ready": "FAIL"},
        "selected_robot_base_frame": "NONE",
        "stable_window_sec": getattr(args, "timeout_sec", 0),
        "safe_pose": False,
        "failure_reasons": [reason],
    }


def write_json(path, data):
    with open(path, "w", encoding="utf-8") as f:
        f.write(json.dumps(data, ensure_ascii=False, sort_keys=True) + "\n")
    print(json.dumps(data, ensure_ascii=False, sort_keys=True))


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
    parser.add_argument("--spawn-status", default="PASS")
    parser.add_argument("--timeout-sec", type=float, default=12.0)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()

    ros_domain_id = os.environ.get("ROS_DOMAIN_ID", "")
    ground_domain_id = os.environ.get("GROUND_EXPLORE_ROS_DOMAIN_ID", "")
    if not ros_domain_id or not ground_domain_id or ros_domain_id != ground_domain_id:
        data = fail_payload(args, "DOMAIN_CONTRACT_VIOLATION")
        data["ros_domain_id"] = ros_domain_id or "UNKNOWN"
        data["ground_explore_ros_domain_id"] = ground_domain_id or "UNKNOWN"
        data["domain_contract"] = "FAIL"
        write_json(args.output, data)
        return 10

    try:
        import rclpy
        from rclpy.node import Node
        from sensor_msgs.msg import LaserScan, Imu, JointState
        from nav_msgs.msg import Odometry
        from gazebo_msgs.msg import ModelStates
        from gazebo_msgs.srv import GetEntityState, GetModelState
        from rclpy.duration import Duration
        from rclpy.time import Time
        import tf2_ros
    except Exception as exc:
        data = fail_payload(args, "IMPORT_FAILED:%s" % exc)
        write_json(args.output, data)
        return 2

    class EvalNode(Node):
        def __init__(self):
            super().__init__("ground_explore_v8_6_domain_consistent_eval")
            self.scan_samples = []
            self.odom_samples = []
            self.imu_samples = []
            self.joint_received = False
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
            self.scan_samples.append(msg)

        def on_odom(self, msg):
            self.odom_samples.append(msg)

        def on_imu(self, msg):
            self.imu_samples.append(msg)

        def on_joint(self, _msg):
            self.joint_received = True

        def on_model_states(self, msg):
            self.model_states = msg

    rclpy.init(args=None)
    node = EvalNode()
    deadline = time.time() + args.timeout_sec
    while time.time() < deadline:
        rclpy.spin_once(node, timeout_sec=0.2)

    reasons = []
    inside_bounds = args.x_min <= args.x <= args.x_max and args.y_min <= args.y <= args.y_max
    if not inside_bounds:
        reasons.append("REQUESTED_POSE_OUTSIDE_BOUNDS")
    if args.spawn_status != "PASS":
        reasons.append("SPAWN_STATUS_NOT_PASS")

    entity_state = {"available": "FAIL"}
    entity_pose = None
    services = [s[0] for s in node.get_service_names_and_types()]
    for service_name, srv_type in [
        ("/get_entity_state", GetEntityState),
        ("/gazebo/get_entity_state", GetEntityState),
    ]:
        if service_name in services:
            client = node.create_client(srv_type, service_name)
            if client.wait_for_service(timeout_sec=0.8):
                req = srv_type.Request()
                req.name = args.robot_name
                req.reference_frame = "world"
                fut = client.call_async(req)
                rclpy.spin_until_future_complete(node, fut, timeout_sec=1.5)
                res = fut.result()
                if res is not None and bool(res.success):
                    entity_pose = res.state.pose
                    entity_state = {"available": "PASS", "source": service_name}
                    break
    if entity_pose is None:
        for service_name in ["/get_model_state", "/gazebo/get_model_state"]:
            if service_name in services:
                client = node.create_client(GetModelState, service_name)
                if client.wait_for_service(timeout_sec=0.8):
                    req = GetModelState.Request()
                    req.model_name = args.robot_name
                    req.relative_entity_name = "world"
                    fut = client.call_async(req)
                    rclpy.spin_until_future_complete(node, fut, timeout_sec=1.5)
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
        entity_state.update(pose_to_dict(entity_pose))

    scan = {"received": "FAIL", "sample_count": len(node.scan_samples), "valid_count": 0}
    if node.scan_samples:
        last = node.scan_samples[-1]
        vals = [float(v) for v in last.ranges if finite(v) and float(v) > 0.0]
        scan.update({
            "received": "PASS",
            "valid_count": len(vals),
            "min": min(vals) if vals else "UNKNOWN",
            "mean": (sum(vals) / len(vals)) if vals else "UNKNOWN",
            "max": max(vals) if vals else "UNKNOWN",
        })

    odom = {"received": "FAIL", "sample_count": len(node.odom_samples)}
    odom_drift = 999.0
    if node.odom_samples:
        first = pose_to_dict(node.odom_samples[0].pose.pose)
        last = pose_to_dict(node.odom_samples[-1].pose.pose)
        odom_drift = math.hypot(last["x"] - first["x"], last["y"] - first["y"])
        odom.update(last)
        odom.update({
            "received": "PASS",
            "pose_finite": "PASS" if all(finite(last[k]) for k in ["x", "y", "z", "roll_deg", "pitch_deg"]) else "FAIL",
            "close_to_spawn": "PASS" if abs(last["x"] - args.x) <= 0.75 and abs(last["y"] - args.y) <= 0.75 else "FAIL",
            "drift_m": odom_drift,
        })

    imu = {"received": "FAIL", "sample_count": len(node.imu_samples)}
    if node.imu_samples:
        r, p, y = q_to_rpy_deg(node.imu_samples[-1].orientation)
        imu.update({"received": "PASS", "roll_deg": r, "pitch_deg": p, "yaw_deg": y})

    joint_states = {"received": "PASS" if node.joint_received else "FAIL"}
    tf = {"tf_odom_base_ready": "FAIL", "tf_base_static_ready": "FAIL"}
    selected_frame = "NONE"
    for base in ["base_footprint", "base_link", "base_scan"]:
        try:
            trans = node.tf_buffer.lookup_transform("odom", base, Time(), timeout=Duration(seconds=1.5))
            tx = trans.transform.translation.x
            ty = trans.transform.translation.y
            if finite(tx) and finite(ty) and abs(tx) < 50 and abs(ty) < 50 and args.x_min - 1.0 <= tx <= args.x_max + 1.0 and args.y_min - 1.0 <= ty <= args.y_max + 1.0:
                tf.update({"tf_odom_base_ready": "PASS", "odom_base_x": tx, "odom_base_y": ty, "odom_base_frame": base})
                selected_frame = base
                break
            reasons.append("TF_ODOM_BASE_ABNORMAL_%s" % base)
        except Exception:
            pass
    for parent, child in [("base_footprint", "base_link"), ("base_link", "base_scan")]:
        try:
            node.tf_buffer.lookup_transform(parent, child, Time(), timeout=Duration(seconds=1.0))
            tf["tf_base_static_ready"] = "PASS"
            break
        except Exception:
            pass
    if tf["tf_base_static_ready"] != "PASS" and selected_frame != "NONE":
        tf["tf_base_static_ready"] = "PARTIAL_ACCEPTABLE"

    try:
        mo = node.tf_buffer.lookup_transform("map", "odom", Time(), timeout=Duration(seconds=0.3))
        z = mo.transform.translation.z
        r, p, _ = q_to_rpy_deg(mo.transform.rotation)
        tf.update({"map_odom_present_before_slam": "YES", "map_odom_z": z, "map_odom_roll_deg": r, "map_odom_pitch_deg": p})
        if abs(z) > 0.25 or abs(r) > 5 or abs(p) > 5:
            reasons.append("MAP_ODOM_ABNORMAL_BEFORE_SLAM")
    except Exception:
        tf["map_odom_present_before_slam"] = "NO"

    # Common gates.
    if not inside_bounds:
        pass
    if scan["received"] != "PASS" or scan.get("valid_count", 0) < 50:
        reasons.append("SCAN_INVALID_OR_TOO_SPARSE")
    if scan.get("sample_count", 0) < 2:
        reasons.append("SCAN_NOT_CONTINUOUS")
    if odom["received"] != "PASS":
        reasons.append("ODOM_NOT_RECEIVED")
    else:
        if odom.get("pose_finite") != "PASS":
            reasons.append("ODOM_POSE_NOT_FINITE")
        if odom.get("close_to_spawn") != "PASS":
            reasons.append("ODOM_NOT_CLOSE_TO_SPAWN")
        if not (args.x_min <= odom.get("x", 9999) <= args.x_max and args.y_min <= odom.get("y", 9999) <= args.y_max):
            reasons.append("ODOM_OUTSIDE_BOUNDS")
        if abs(odom.get("roll_deg", 999)) > 8 or abs(odom.get("pitch_deg", 999)) > 8:
            reasons.append("ODOM_ROLL_PITCH_UNSTABLE")
        if odom_drift > 0.10:
            reasons.append("ODOM_DRIFT_TOO_HIGH")
    if imu["received"] == "PASS":
        if abs(imu.get("roll_deg", 999)) > 8 or abs(imu.get("pitch_deg", 999)) > 8:
            reasons.append("IMU_ROLL_PITCH_UNSTABLE")
    if tf["tf_odom_base_ready"] != "PASS":
        reasons.append("TF_ODOM_BASE_NOT_READY")
    if tf["tf_base_static_ready"] not in ["PASS", "PARTIAL_ACCEPTABLE"]:
        reasons.append("TF_BASE_STATIC_NOT_READY")

    physics_mode = "FAIL"
    entity_required = "YES"
    if entity_state["available"] == "PASS":
        if abs(entity_state.get("roll_deg", 999)) > 5 or abs(entity_state.get("pitch_deg", 999)) > 5:
            reasons.append("ENTITY_ROLL_PITCH_UNSTABLE")
        if not (0.0 <= entity_state.get("z", 999) <= 0.25):
            reasons.append("ENTITY_Z_UNSTABLE")
        if not reasons:
            physics_mode = "FULL_PHYSICS_PASS"
    else:
        entity_required = "NO"
        if scan["received"] == "PASS" and scan.get("valid_count", 0) >= 100 and odom.get("received") == "PASS" and odom.get("pose_finite") == "PASS" and odom.get("close_to_spawn") == "PASS" and imu.get("received") == "PASS" and abs(imu.get("roll_deg", 999)) <= 5 and abs(imu.get("pitch_deg", 999)) <= 5 and abs(odom.get("roll_deg", 999)) <= 5 and abs(odom.get("pitch_deg", 999)) <= 5 and tf.get("tf_odom_base_ready") == "PASS" and selected_frame != "NONE" and odom_drift <= 0.10:
            physics_mode = "DEGRADED_PHYSICS_PASS"
        else:
            reasons.append("ENTITY_STATE_UNAVAILABLE_AND_DEGRADED_GATES_NOT_MET")

    if physics_mode == "DEGRADED_PHYSICS_PASS":
        reasons = [r for r in reasons if r not in ["ENTITY_STATE_UNAVAILABLE", "ENTITY_STATE_UNAVAILABLE_AND_DEGRADED_GATES_NOT_MET"]]
        if any(r for r in reasons if r not in ["TF_BASE_STATIC_NOT_READY"]):
            physics_mode = "FAIL"
    status = "PASS" if physics_mode in ["FULL_PHYSICS_PASS", "DEGRADED_PHYSICS_PASS"] and not [r for r in reasons if r != "TF_BASE_STATIC_NOT_READY"] else "FAIL"
    if status == "PASS" and physics_mode == "DEGRADED_PHYSICS_PASS":
        degraded_reason = "ENTITY_STATE_UNAVAILABLE_BUT_ODOM_IMU_SCAN_TF_STABLE"
    else:
        degraded_reason = "NONE"

    # Deduplicate.
    dedup = []
    for r in reasons:
        if r not in dedup:
            dedup.append(r)
    data = {
        "candidate_index": args.candidate_index,
        "requested_pose": {"x": args.x, "y": args.y, "z": args.z, "yaw": args.yaw},
        "bounds": {"x_min": args.x_min, "x_max": args.x_max, "y_min": args.y_min, "y_max": args.y_max},
        "status": status,
        "physics_pass_mode": physics_mode,
        "ros_domain_id": ros_domain_id,
        "ground_explore_ros_domain_id": ground_domain_id,
        "domain_contract": "PASS",
        "entity_state_required": entity_required,
        "degraded_reason": degraded_reason,
        "entity_state": entity_state,
        "odom": odom,
        "imu": imu,
        "scan": scan,
        "joint_states": joint_states,
        "tf": tf,
        "selected_robot_base_frame": selected_frame,
        "stable_window_sec": args.timeout_sec,
        "safe_pose": status == "PASS",
        "failure_reasons": [] if status == "PASS" else dedup,
    }
    write_json(args.output, data)
    node.destroy_node()
    rclpy.shutdown()
    return 0 if status == "PASS" else 10


if __name__ == "__main__":
    try:
        sys.exit(main())
    except SystemExit:
        raise
    except Exception as exc:
        out = None
        if "--output" in sys.argv:
            try:
                out = sys.argv[sys.argv.index("--output") + 1]
            except Exception:
                out = None
        payload = {"status": "FAIL", "physics_pass_mode": "FAIL", "safe_pose": False, "failure_reasons": ["UNHANDLED_ERROR:%s" % exc]}
        if out:
            try:
                write_json(out, payload)
                sys.exit(2)
            except Exception:
                pass
        print(json.dumps(payload, ensure_ascii=False, sort_keys=True))
        sys.exit(2)
