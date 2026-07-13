#!/usr/bin/env python3
import argparse
import csv
import json
import math
import pathlib
import sqlite3
from bisect import bisect_left

import rosbag2_py
from rclpy.serialization import deserialize_message
from geometry_msgs.msg import PoseStamped
from livox_ros_driver2.msg import CustomMsg


def q_norm(q):
    n = math.sqrt(q.x*q.x + q.y*q.y + q.z*q.z + q.w*q.w)
    if n == 0:
        return (0.0, 0.0, 0.0, 1.0)
    return (q.x/n, q.y/n, q.z/n, q.w/n)


def q_to_mat(q):
    x, y, z, w = q_norm(q)
    return (
        (1 - 2*y*y - 2*z*z, 2*x*y - 2*z*w, 2*x*z + 2*y*w),
        (2*x*y + 2*z*w, 1 - 2*x*x - 2*z*z, 2*y*z - 2*x*w),
        (2*x*z - 2*y*w, 2*y*z + 2*x*w, 1 - 2*x*x - 2*y*y),
    )


def mat_t(m):
    return ((m[0][0], m[1][0], m[2][0]), (m[0][1], m[1][1], m[2][1]), (m[0][2], m[1][2], m[2][2]))


def mv(m, v):
    return (
        m[0][0]*v[0] + m[0][1]*v[1] + m[0][2]*v[2],
        m[1][0]*v[0] + m[1][1]*v[1] + m[1][2]*v[2],
        m[2][0]*v[0] + m[2][1]*v[1] + m[2][2]*v[2],
    )


def add(a, b):
    return (a[0]+b[0], a[1]+b[1], a[2]+b[2])


def sub(a, b):
    return (a[0]-b[0], a[1]-b[1], a[2]-b[2])


def stamp_sec(stamp):
    return stamp.sec + stamp.nanosec * 1e-9


def topic_rows(bag, topic):
    dbs = sorted(pathlib.Path(bag).glob("*.db3"))
    if not dbs:
        raise RuntimeError("no db3 file in bag")
    conn = sqlite3.connect(str(dbs[0]))
    row = conn.execute("select id from topics where name=?", (topic,)).fetchone()
    if row is None:
        return
    topic_id = row[0]
    for t, data in conn.execute("select timestamp,data from messages where topic_id=? order by timestamp", (topic_id,)):
        yield t, data


def load_poses(bag):
    poses = []
    for _, data in topic_rows(bag, "/localization/pose"):
        msg = deserialize_message(data, PoseStamped)
        p = msg.pose.position
        poses.append({
            "stamp": stamp_sec(msg.header.stamp),
            "frame": msg.header.frame_id,
            "p": (p.x, p.y, p.z),
            "q": msg.pose.orientation,
            "R": q_to_mat(msg.pose.orientation),
        })
    return poses


def segment_poses(poses, jump_thresh_m, yaw_jump_thresh_rad):
    segments = []
    resets = []
    start = 0
    prev_yaw = None
    for i in range(1, len(poses)):
        a, b = poses[i-1], poses[i]
        dt = b["stamp"] - a["stamp"]
        d = math.dist(a["p"], b["p"])
        yaw_a = yaw_from_mat(a["R"])
        yaw_b = yaw_from_mat(b["R"])
        dy = abs(angle_delta(yaw_a, yaw_b))
        if dt <= 0 or d > jump_thresh_m or dy > yaw_jump_thresh_rad:
            segments.append((start, i-1))
            resets.append({"stamp": b["stamp"], "index": i, "dt": dt, "jump_m": d, "yaw_jump_rad": dy})
            start = i
    segments.append((start, len(poses)-1))
    return segments, resets


def yaw_from_mat(R):
    return math.atan2(R[1][0], R[0][0])


def angle_delta(a, b):
    d = b - a
    while d > math.pi:
        d -= 2*math.pi
    while d < -math.pi:
        d += 2*math.pi
    return d


def choose_segment(poses, segments):
    best = None
    best_score = -1.0
    for s, e in segments:
        if e <= s:
            continue
        duration = poses[e]["stamp"] - poses[s]["stamp"]
        count = e - s + 1
        path = sum(math.dist(poses[i-1]["p"], poses[i]["p"]) for i in range(s+1, e+1))
        score = duration if count >= 100 else 0.0
        if score > best_score:
            best_score = score
            best = (s, e, duration, count, path)
    return best


def nearest_pose(poses, stamps, t, max_dt):
    idx = bisect_left(stamps, t)
    cand = []
    if idx < len(stamps):
        cand.append(idx)
    if idx > 0:
        cand.append(idx-1)
    if not cand:
        return None
    best = min(cand, key=lambda i: abs(stamps[i] - t))
    if abs(stamps[best] - t) > max_dt:
        return None
    return poses[best]


def grid_index(x, y, origin_x, origin_y, res, w, h):
    ix = int(math.floor((x - origin_x) / res))
    iy = int(math.floor((y - origin_y) / res))
    if ix < 0 or iy < 0 or ix >= w or iy >= h:
        return None
    return ix, iy


def bresenham(x0, y0, x1, y1):
    dx = abs(x1 - x0)
    dy = -abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx + dy
    x, y = x0, y0
    while True:
        yield x, y
        if x == x1 and y == y1:
            break
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x += sx
        if e2 <= dx:
            err += dx
            y += sy


def write_ply(path, voxels, voxel_size):
    with path.open("w") as f:
        f.write("ply\nformat ascii 1.0\n")
        f.write(f"element vertex {len(voxels)}\n")
        f.write("property float x\nproperty float y\nproperty float z\nend_header\n")
        for k in sorted(voxels):
            f.write(f"{(k[0]+0.5)*voxel_size:.4f} {(k[1]+0.5)*voxel_size:.4f} {(k[2]+0.5)*voxel_size:.4f}\n")


def write_pgm(path, data, w, h):
    # PGM stores top row first; OccupancyGrid stores bottom row first.
    with path.open("wb") as f:
        f.write(f"P5\n{w} {h}\n255\n".encode())
        for y in range(h-1, -1, -1):
            row = bytearray()
            for x in range(w):
                v = data[y*w+x]
                if v < 0:
                    row.append(205)
                elif v >= 65:
                    row.append(0)
                else:
                    row.append(254)
            f.write(row)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bag", required=True)
    ap.add_argument("--out", required=True)
    ap.add_argument("--voxel", type=float, default=0.20)
    ap.add_argument("--map-resolution", type=float, default=0.20)
    ap.add_argument("--jump-thresh-m", type=float, default=2.0)
    ap.add_argument("--yaw-jump-thresh-rad", type=float, default=1.0)
    ap.add_argument("--max-pose-dt", type=float, default=0.08)
    ap.add_argument("--max-clouds", type=int, default=0)
    ap.add_argument("--free-ray-stride", type=int, default=80)
    args = ap.parse_args()
    bag = pathlib.Path(args.bag)
    out = pathlib.Path(args.out)
    out.mkdir(parents=True, exist_ok=True)

    poses = load_poses(bag)
    segments, resets = segment_poses(poses, args.jump_thresh_m, args.yaw_jump_thresh_rad)
    chosen = choose_segment(poses, segments)
    if not chosen:
        raise RuntimeError("no valid continuous pose segment")
    s, e, duration, count, path_len = chosen
    selected = poses[s:e+1]
    stamps = [p["stamp"] for p in selected]
    origin_pose = selected[0]
    R0t = mat_t(origin_pose["R"])
    p0 = origin_pose["p"]

    ext_R = ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))
    ext_T = (0.04165, 0.02326, -0.0284)

    voxels = set()
    occupied_xy = set()
    free_rays = []
    traj_xy = []
    lidar_msgs = 0
    used_lidar_msgs = 0
    raw_points = 0
    finite_points = 0
    used_points = 0
    skipped_no_pose = 0
    min_xyz = [float("inf")] * 3
    max_xyz = [float("-inf")] * 3
    cloud_rows = []

    start_t = selected[0]["stamp"]
    end_t = selected[-1]["stamp"]
    start_ns = int((start_t - 0.2) * 1e9)
    end_ns = int((end_t + 0.2) * 1e9)
    for db_time_ns, data in topic_rows(bag, "/livox/lidar"):
        if db_time_ns < start_ns:
            continue
        if db_time_ns > end_ns:
            break
        msg = deserialize_message(data, CustomMsg)
        t = stamp_sec(msg.header.stamp)
        if t > end_t:
            break
        if t < start_t or t > end_t:
            continue
        lidar_msgs += 1
        if args.max_clouds and used_lidar_msgs >= args.max_clouds:
            break
        pose = nearest_pose(selected, stamps, t, args.max_pose_dt)
        if pose is None:
            skipped_no_pose += 1
            continue
        used_lidar_msgs += 1
        R = pose["R"]
        p = pose["p"]
        p_local = mv(R0t, sub(p, p0))
        traj_xy.append((p_local[0], p_local[1]))
        cloud_used = 0
        cloud_finite = 0
        for j, pt in enumerate(msg.points):
            raw_points += 1
            x, y, z = pt.x, pt.y, pt.z
            if not (math.isfinite(x) and math.isfinite(y) and math.isfinite(z)):
                continue
            if x == 0.0 and y == 0.0 and z == 0.0:
                continue
            r = math.sqrt(x*x + y*y + z*z)
            if r < 0.8 or r > 60.0:
                continue
            cloud_finite += 1
            finite_points += 1
            body = add(mv(ext_R, (x, y, z)), ext_T)
            world = add(mv(R, body), p)
            local = mv(R0t, sub(world, p0))
            vx = math.floor(local[0] / args.voxel)
            vy = math.floor(local[1] / args.voxel)
            vz = math.floor(local[2] / args.voxel)
            voxels.add((vx, vy, vz))
            for k in range(3):
                min_xyz[k] = min(min_xyz[k], local[k])
                max_xyz[k] = max(max_xyz[k], local[k])
            if 0.08 <= local[2] <= 1.80:
                occupied_xy.add((local[0], local[1]))
            if j % args.free_ray_stride == 0 and -0.2 <= local[2] <= 1.2 and r <= 12.0:
                free_rays.append((p_local[0], p_local[1], local[0], local[1]))
            cloud_used += 1
        used_points += cloud_used
        cloud_rows.append([t, msg.point_num, len(msg.points), cloud_finite, cloud_used, len(voxels)])

    if not voxels:
        raise RuntimeError("no voxels generated from selected segment")
    margin = 3.0
    min_x = min(min_xyz[0], *(x for x, _ in traj_xy)) - margin
    max_x = max(max_xyz[0], *(x for x, _ in traj_xy)) + margin
    min_y = min(min_xyz[1], *(y for _, y in traj_xy)) - margin
    max_y = max(max_xyz[1], *(y for _, y in traj_xy)) + margin
    res = args.map_resolution
    w = max(10, int(math.ceil((max_x - min_x) / res)))
    h = max(10, int(math.ceil((max_y - min_y) / res)))
    data = [-1] * (w * h)

    for x0, y0, x1, y1 in free_rays:
        a = grid_index(x0, y0, min_x, min_y, res, w, h)
        b = grid_index(x1, y1, min_x, min_y, res, w, h)
        if a is None or b is None:
            continue
        for x, y in bresenham(a[0], a[1], b[0], b[1]):
            data[y*w+x] = 0
    robot_radius = 0.5
    rr = max(1, int(math.ceil(robot_radius / res)))
    for tx, ty in traj_xy:
        c = grid_index(tx, ty, min_x, min_y, res, w, h)
        if c is None:
            continue
        for dy in range(-rr, rr+1):
            for dx in range(-rr, rr+1):
                if dx*dx + dy*dy <= rr*rr:
                    x = c[0] + dx
                    y = c[1] + dy
                    if 0 <= x < w and 0 <= y < h:
                        data[y*w+x] = 0
    for ox, oy in occupied_xy:
        c = grid_index(ox, oy, min_x, min_y, res, w, h)
        if c is not None:
            data[c[1]*w+c[0]] = 100

    unknown = sum(1 for v in data if v < 0)
    free = sum(1 for v in data if v == 0)
    occ = sum(1 for v in data if v > 0)
    total = len(data)

    ply = out / "compatibility_map_voxels.ply"
    pgm = out / "compatibility_map.pgm"
    yaml = out / "compatibility_map.yaml"
    write_ply(ply, voxels, args.voxel)
    write_pgm(pgm, data, w, h)
    yaml.write_text(
        f"image: {pgm.name}\nmode: trinary\nresolution: {res}\norigin: [{min_x}, {min_y}, 0.0]\nnegate: 0\noccupied_thresh: 0.65\nfree_thresh: 0.25\n"
    )

    with (out / "compatibility_pose_segments.csv").open("w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["segment_index", "start_stamp", "end_stamp", "duration_sec", "pose_count", "path_length_m", "selected"])
        for idx, (ss, ee) in enumerate(segments):
            plen = sum(math.dist(poses[i-1]["p"], poses[i]["p"]) for i in range(ss+1, ee+1))
            wr.writerow([idx, poses[ss]["stamp"], poses[ee]["stamp"], poses[ee]["stamp"]-poses[ss]["stamp"], ee-ss+1, plen, ss == s and ee == e])
    with (out / "compatibility_pose_reset_events.csv").open("w", newline="") as f:
        wr = csv.DictWriter(f, fieldnames=["stamp", "index", "dt", "jump_m", "yaw_jump_rad"])
        wr.writeheader()
        wr.writerows(resets)
    with (out / "compatibility_cloud_metrics.csv").open("w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["stamp", "point_num", "points_len", "finite_used_candidates", "used_points", "voxel_count"])
        wr.writerows(cloud_rows)

    metrics = {
        "localization_source": "/localization/pose",
        "lidar_source": "/livox/lidar",
        "mapping_backend": "REAL_BAG_POSE_CLOUD_COMPATIBILITY_BACKEND",
        "extrinsic_source": "fast_livo/config/mid360.yaml extrin_calib extrinsic_T/extrinsic_R",
        "extrinsic_T": ext_T,
        "extrinsic_R": ext_R,
        "selected_segment_start": start_t,
        "selected_segment_end": end_t,
        "selected_segment_duration_sec": duration,
        "selected_segment_pose_count": count,
        "selected_segment_path_length_m": path_len,
        "reset_event_count": len(resets),
        "lidar_messages_in_segment": lidar_msgs,
        "lidar_messages_used": used_lidar_msgs,
        "lidar_messages_skipped_no_pose": skipped_no_pose,
        "raw_points_seen": raw_points,
        "finite_points_used": finite_points,
        "voxel_size_m": args.voxel,
        "voxel_count": len(voxels),
        "bbox_x_m": max_xyz[0] - min_xyz[0],
        "bbox_y_m": max_xyz[1] - min_xyz[1],
        "bbox_z_m": max_xyz[2] - min_xyz[2],
        "map_resolution_m": res,
        "map_width": w,
        "map_height": h,
        "map_origin_x": min_x,
        "map_origin_y": min_y,
        "map_unknown_cells": unknown,
        "map_free_cells": free,
        "map_occupied_cells": occ,
        "map_unknown_ratio": unknown / total,
        "map_free_ratio": free / total,
        "map_occupied_ratio": occ / total,
        "ply_path": str(ply),
        "map_yaml_path": str(yaml),
    }
    (out / "compatibility_metrics.json").write_text(json.dumps(metrics, indent=2))
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()
