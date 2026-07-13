#!/usr/bin/env python3
import argparse
import csv
import heapq
import json
import math
import struct
from bisect import bisect_left
from pathlib import Path

import numpy as np
import rosbag2_py
from PIL import Image
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message


FIELD_FORMATS = {1: ("b", 1), 2: ("B", 1), 3: ("h", 2), 4: ("H", 2), 5: ("i", 4), 6: ("I", 4), 7: ("f", 4), 8: ("d", 8)}


def stamp(msg):
    return msg.header.stamp.sec + msg.header.stamp.nanosec * 1e-9


def iter_xyz(msg, stride):
    offsets = {}
    endian = ">" if msg.is_bigendian else "<"
    for f in msg.fields:
        if f.name in ("x", "y", "z") and f.datatype in FIELD_FORMATS:
            offsets[f.name] = (f.offset, endian + FIELD_FORMATS[f.datatype][0])
    if len(offsets) != 3:
        return
    data = bytes(msg.data)
    total = msg.width * msg.height
    for i in range(0, total, stride):
        base = (i // msg.width) * msg.row_step + (i % msg.width) * msg.point_step
        try:
            x = float(struct.unpack_from(offsets["x"][1], data, base + offsets["x"][0])[0])
            y = float(struct.unpack_from(offsets["y"][1], data, base + offsets["y"][0])[0])
            z = float(struct.unpack_from(offsets["z"][1], data, base + offsets["z"][0])[0])
        except Exception:
            continue
        if math.isfinite(x) and math.isfinite(y) and math.isfinite(z):
            yield x, y, z


def bresenham(x0, y0, x1, y1):
    pts = []
    dx = abs(x1 - x0)
    dy = -abs(y1 - y0)
    sx = 1 if x0 < x1 else -1
    sy = 1 if y0 < y1 else -1
    err = dx + dy
    x, y = x0, y0
    while True:
        pts.append((x, y))
        if x == x1 and y == y1:
            return pts
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x += sx
        if e2 <= dx:
            err += dx
            y += sy


def world_to_cell(x, y, origin_x, origin_y, res, width, height):
    cx = int(math.floor((x - origin_x) / res))
    cy = int(math.floor((y - origin_y) / res))
    if 0 <= cx < width and 0 <= cy < height:
        return cx, cy
    return None


def footprint_state(grid, cx, cy, radius, res):
    r = int(math.ceil(radius / res))
    unknown = False
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if math.hypot(dx * res, dy * res) > radius:
                continue
            x, y = cx + dx, cy + dy
            if not (0 <= y < grid.shape[0] and 0 <= x < grid.shape[1]):
                return "OUTSIDE_MAP"
            if grid[y, x] > 50:
                return "OCCUPIED"
            if grid[y, x] < 0:
                unknown = True
    return "UNKNOWN" if unknown else "FREE"


def configuration_space(grid, radius, res):
    blocked = grid != 0
    inflated = blocked.copy()
    r = int(math.ceil(radius / res))
    ys, xs = np.where(blocked)
    for y, x in zip(ys, xs):
        y0, y1 = max(0, y - r), min(grid.shape[0], y + r + 1)
        x0, x1 = max(0, x - r), min(grid.shape[1], x + r + 1)
        for yy in range(y0, y1):
            for xx in range(x0, x1):
                if math.hypot((xx - x) * res, (yy - y) * res) <= radius:
                    inflated[yy, xx] = True
    return ~inflated


def component(mask, sx, sy):
    comp = np.zeros_like(mask, dtype=bool)
    if not (0 <= sy < mask.shape[0] and 0 <= sx < mask.shape[1]) or not mask[sy, sx]:
        return comp
    stack = [(sx, sy)]
    comp[sy, sx] = True
    while stack:
        x, y = stack.pop()
        for nx, ny in ((x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)):
            if 0 <= ny < mask.shape[0] and 0 <= nx < mask.shape[1] and mask[ny, nx] and not comp[ny, nx]:
                comp[ny, nx] = True
                stack.append((nx, ny))
    return comp


def astar(mask, start, goal):
    sx, sy = start
    gx, gy = goal
    q = [(0.0, sx, sy)]
    came = {}
    cost = {(sx, sy): 0.0}
    nbrs = [(1, 0, 1.0), (-1, 0, 1.0), (0, 1, 1.0), (0, -1, 1.0), (1, 1, 1.414), (1, -1, 1.414), (-1, 1, 1.414), (-1, -1, 1.414)]
    while q:
        _, x, y = heapq.heappop(q)
        if (x, y) == (gx, gy):
            path = [(x, y)]
            while (x, y) != (sx, sy):
                x, y = came[(x, y)]
                path.append((x, y))
            return list(reversed(path))
        for dx, dy, step in nbrs:
            nx, ny = x + dx, y + dy
            if not (0 <= ny < mask.shape[0] and 0 <= nx < mask.shape[1]) or not mask[ny, nx]:
                continue
            nc = cost[(x, y)] + step
            if nc < cost.get((nx, ny), 1e18):
                cost[(nx, ny)] = nc
                came[(nx, ny)] = (x, y)
                heapq.heappush(q, (nc + math.hypot(nx - gx, ny - gy), nx, ny))
    return []


def save_png(grid, path, robot=None, goals=None):
    img = np.zeros((*grid.shape, 3), dtype=np.uint8)
    img[grid < 0] = (127, 127, 127)
    img[grid == 0] = (255, 255, 255)
    img[grid > 50] = (0, 0, 0)
    if robot:
        x, y = robot
        img[max(0, y - 2): y + 3, max(0, x - 2): x + 3] = (255, 0, 0)
    if goals:
        for x, y in goals:
            img[max(0, y - 1): y + 2, max(0, x - 1): x + 2] = (0, 0, 255)
    Image.fromarray(np.flipud(img)).save(path)


def nearest_odom(odoms, stamps, s):
    i = bisect_left(stamps, s)
    candidates = []
    if i < len(odoms):
        candidates.append(odoms[i])
    if i:
        candidates.append(odoms[i - 1])
    return min(candidates, key=lambda row: abs(row[0] - s)) if candidates else None


def build_profile(args, profile, odoms, stamps, cloud_records, outdir):
    res = profile["resolution"]
    xs = [o[1] for o in odoms]
    ys = [o[2] for o in odoms]
    margin = profile["max_ray_range"] + 5.0
    origin_x = math.floor((min(xs) - margin) / res) * res
    origin_y = math.floor((min(ys) - margin) / res) * res
    max_x = math.ceil((max(xs) + margin) / res) * res
    max_y = math.ceil((max(ys) + margin) / res) * res
    width = int(math.ceil((max_x - origin_x) / res))
    height = int(math.ceil((max_y - origin_y) / res))
    hit = np.zeros((height, width), dtype=np.int16)
    miss = np.zeros((height, width), dtype=np.int16)
    stats = dict(profile=profile["name"], raytraced_frame_count=0, sync_drop_count=0, sync_error_sum=0.0,
                 sync_error_max=0.0, self_filtered_point_count=0, ground_point_count=0,
                 obstacle_point_count=0, ignored_point_count=0, raytrace_free_update_count=0,
                 raytrace_hit_update_count=0, footprint_cleared_cell_count=0)
    for idx, (s, msg) in enumerate(cloud_records):
        od = nearest_odom(odoms, stamps, s)
        if od is None or abs(od[0] - s) > profile["max_sync_error"]:
            stats["sync_drop_count"] += 1
            continue
        ox, oy, oz = od[1], od[2], od[3]
        stats["sync_error_sum"] += abs(od[0] - s)
        stats["sync_error_max"] = max(stats["sync_error_max"], abs(od[0] - s))
        for x, y, z in iter_xyz(msg, profile["point_stride"]):
            rng = math.hypot(x - ox, y - oy)
            if rng < profile["min_ray_range"]:
                stats["self_filtered_point_count"] += 1
                continue
            if rng > profile["max_ray_range"]:
                stats["ignored_point_count"] += 1
                continue
            hval = z - oz if profile["height_mode"] == "relative_odom" else z
            end = world_to_cell(x, y, origin_x, origin_y, res, width, height)
            start = world_to_cell(ox, oy, origin_x, origin_y, res, width, height)
            if end is None or start is None:
                stats["ignored_point_count"] += 1
                continue
            if profile["ground_z_min"] <= hval <= profile["ground_z_max"]:
                for cx, cy in bresenham(start[0], start[1], end[0], end[1]):
                    miss[cy, cx] = min(32700, miss[cy, cx] + 1)
                    if hit[cy, cx] > 0:
                        hit[cy, cx] -= 1
                    stats["raytrace_free_update_count"] += 1
                stats["ground_point_count"] += 1
            elif profile["obstacle_z_min"] <= hval <= profile["obstacle_z_max"]:
                cells = bresenham(start[0], start[1], end[0], end[1])
                for cx, cy in cells[:-1]:
                    miss[cy, cx] = min(32700, miss[cy, cx] + 1)
                    if hit[cy, cx] > 0:
                        hit[cy, cx] -= 1
                    stats["raytrace_free_update_count"] += 1
                hit[end[1], end[0]] = min(32700, hit[end[1], end[0]] + 2)
                stats["raytrace_hit_update_count"] += 1
                stats["obstacle_point_count"] += 1
            else:
                stats["ignored_point_count"] += 1
        c = world_to_cell(ox, oy, origin_x, origin_y, res, width, height)
        if c:
            r = int(math.ceil(0.30 / res))
            for dy in range(-r, r + 1):
                for dx in range(-r, r + 1):
                    if math.hypot(dx * res, dy * res) <= 0.30:
                        cx, cy = c[0] + dx, c[1] + dy
                        if 0 <= cx < width and 0 <= cy < height:
                            hit[cy, cx] = 0
                            miss[cy, cx] = max(miss[cy, cx], profile["min_obs"])
                            stats["footprint_cleared_cell_count"] += 1
        stats["raytraced_frame_count"] += 1
    grid = np.full((height, width), -1, dtype=np.int16)
    grid[miss >= profile["min_obs"]] = 0
    grid[hit >= profile["min_obs"]] = 100
    final = odoms[-1]
    robot = world_to_cell(final[1], final[2], origin_x, origin_y, res, width, height)
    total = grid.size
    metrics = {
        **stats,
        "resolution_m": res, "origin_x": origin_x, "origin_y": origin_y, "width": width, "height": height,
        "unknown_ratio": float(np.count_nonzero(grid < 0)) / total,
        "free_ratio": float(np.count_nonzero(grid == 0)) / total,
        "occupied_ratio": float(np.count_nonzero(grid > 50)) / total,
        "robot_x": final[1], "robot_y": final[2], "robot_z": final[3],
        "robot_cell_x": robot[0] if robot else None, "robot_cell_y": robot[1] if robot else None,
        "center_cell_state": "OUTSIDE_MAP", "footprint_0p30_state": "OUTSIDE_MAP",
        "nearest_obstacle_distance_m": math.inf, "nearest_unknown_distance_m": math.inf,
        "nearest_valid_footprint_pose_distance_m": math.inf,
        "configuration_free_component_cells": 0, "configuration_free_component_area_m2": 0.0,
        "configuration_free_component_diameter_m": 0.0, "configuration_valid_goal_candidates": 0,
        "frontier_cell_count": 0,
    }
    goals = []
    paths = []
    if robot:
        cx, cy = robot
        val = grid[cy, cx]
        metrics["center_cell_state"] = "UNKNOWN" if val < 0 else ("OCCUPIED" if val > 50 else "FREE")
        for r in (0.15, 0.20, 0.25, 0.30, 0.35):
            metrics[f"footprint_{r:.2f}_state"] = footprint_state(grid, cx, cy, r, res)
        yy, xx = np.indices(grid.shape)
        dist = np.hypot((xx - cx) * res, (yy - cy) * res)
        occ = dist[grid > 50]; unk = dist[grid < 0]
        metrics["nearest_obstacle_distance_m"] = float(occ.min()) if occ.size else math.inf
        metrics["nearest_unknown_distance_m"] = float(unk.min()) if unk.size else math.inf
        cspace = configuration_space(grid, 0.30, res)
        comp = component(cspace, cx, cy)
        cells = int(np.count_nonzero(comp))
        metrics["configuration_free_component_cells"] = cells
        metrics["configuration_free_component_area_m2"] = cells * res * res
        if cells:
            ysc, xsc = np.where(comp)
            metrics["configuration_free_component_diameter_m"] = float(math.hypot(xsc.max()-xsc.min(), ysc.max()-ysc.min()) * res)
            metrics["configuration_valid_goal_candidates"] = cells
            # Frontier count from original grid.
            free_y, free_x = np.where(grid == 0)
            fcount = 0
            for y0, x0 in zip(free_y, free_x):
                y1, y2 = max(0, y0 - 1), min(height, y0 + 2)
                x1, x2 = max(0, x0 - 1), min(width, x0 + 2)
                if np.any(grid[y1:y2, x1:x2] < 0):
                    fcount += 1
            metrics["frontier_cell_count"] = fcount
            # Select up to 10 goals across distance quantiles.
            coords = list(zip(xsc.tolist(), ysc.tolist()))
            coords.sort(key=lambda p: math.hypot(p[0]-cx, p[1]-cy), reverse=True)
            selected = []
            min_spacing = max(1, int(1.5 / res))
            for p in coords:
                d = math.hypot(p[0]-cx, p[1]-cy) * res
                if d < 1.0:
                    continue
                if all(math.hypot(p[0]-q[0], p[1]-q[1]) >= min_spacing for q in selected):
                    selected.append(p)
                if len(selected) >= 10:
                    break
            for gid, g in enumerate(selected):
                path = astar(comp, (cx, cy), g)
                length = 0.0
                for a, b in zip(path, path[1:]):
                    length += math.hypot(a[0]-b[0], a[1]-b[1]) * res
                goals.append((gid, origin_x + (g[0]+0.5)*res, origin_y + (g[1]+0.5)*res, math.hypot(g[0]-cx, g[1]-cy)*res, bool(path), len(path), length))
                path_file = outdir / "paths" / f"{profile['name']}_goal_{gid:03d}_path.csv"
                path_file.parent.mkdir(parents=True, exist_ok=True)
                with open(path_file, "w", newline="") as f:
                    w = csv.writer(f); w.writerow(["index", "x", "y"])
                    for i, (px, py) in enumerate(path):
                        w.writerow([i, origin_x + (px+0.5)*res, origin_y + (py+0.5)*res])
                paths.append(path_file)
        else:
            valid_y, valid_x = np.where(cspace)
            if valid_x.size:
                metrics["nearest_valid_footprint_pose_distance_m"] = float(np.hypot((valid_x-cx)*res, (valid_y-cy)*res).min())
    save_png(grid, outdir / f"{profile['name']}_map.png", robot=robot, goals=[(world_to_cell(g[1], g[2], origin_x, origin_y, res, width, height)) for g in goals])
    return metrics, goals


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--bag", required=True)
    ap.add_argument("--outdir", required=True)
    ap.add_argument("--max-clouds", type=int, default=0)
    args = ap.parse_args()
    outdir = Path(args.outdir); outdir.mkdir(parents=True, exist_ok=True)
    reader = rosbag2_py.SequentialReader()
    reader.open(rosbag2_py.StorageOptions(uri=args.bag, storage_id="sqlite3"), rosbag2_py.ConverterOptions("", ""))
    types = {t.name: t.type for t in reader.get_all_topics_and_types()}
    odom_t = get_message(types["/aft_mapped_to_init"])
    cloud_t = get_message(types["/cloud_registered"])
    odoms = []; clouds = []; cloud_header_stamps = []
    while reader.has_next():
        topic, data, _ = reader.read_next()
        if topic == "/aft_mapped_to_init":
            m = deserialize_message(data, odom_t)
            p = m.pose.pose.position
            odoms.append((stamp(m), float(p.x), float(p.y), float(p.z)))
        elif topic == "/cloud_registered":
            m = deserialize_message(data, cloud_t)
            clouds.append((stamp(m), m))
            cloud_header_stamps.append(stamp(m))
            if args.max_clouds and len(clouds) >= args.max_clouds:
                break
    stamps = [o[0] for o in odoms]
    profiles = [
        dict(name="p12_raytrace_global_z", resolution=0.20, point_stride=6, min_ray_range=0.55, max_ray_range=20.0,
             height_mode="global", ground_z_min=-0.30, ground_z_max=0.08, obstacle_z_min=0.10, obstacle_z_max=1.80,
             min_obs=2, max_sync_error=0.20),
        dict(name="p12_raytrace_relative_z", resolution=0.20, point_stride=6, min_ray_range=0.55, max_ray_range=20.0,
             height_mode="relative_odom", ground_z_min=-0.30, ground_z_max=0.12, obstacle_z_min=0.18, obstacle_z_max=1.80,
             min_obs=2, max_sync_error=0.20),
        dict(name="p12_raytrace_sparse_obs", resolution=0.20, point_stride=8, min_ray_range=0.70, max_ray_range=15.0,
             height_mode="global", ground_z_min=-0.40, ground_z_max=0.08, obstacle_z_min=0.20, obstacle_z_max=1.50,
             min_obs=3, max_sync_error=0.20),
    ]
    all_metrics = []
    all_goals = []
    for prof in profiles:
        metrics, goals = build_profile(args, prof, odoms, stamps, clouds, outdir)
        all_metrics.append(metrics)
        for g in goals:
            all_goals.append((prof["name"], *g))
    with open(outdir / "04_projection_profile_metrics.csv", "w", newline="") as f:
        keys = sorted({k for row in all_metrics for k in row})
        w = csv.DictWriter(f, fieldnames=keys)
        w.writeheader(); w.writerows(all_metrics)
    with open(outdir / "05_goal_candidates.csv", "w", newline="") as f:
        w = csv.writer(f); w.writerow(["profile", "goal_id", "x", "y", "distance_m", "astar_success", "path_pose_count", "path_length_m"])
        w.writerows(all_goals)
    summary = {
        "bag": args.bag,
        "odom_count": len(odoms),
        "cloud_count": len(clouds),
        "cloud_header_start": cloud_header_stamps[0] if cloud_header_stamps else None,
        "cloud_header_end": cloud_header_stamps[-1] if cloud_header_stamps else None,
        "cloud_header_duration_sec": (cloud_header_stamps[-1]-cloud_header_stamps[0]) if len(cloud_header_stamps) > 1 else 0,
        "expected_1hz_map_count_by_header_time": int(math.floor(cloud_header_stamps[-1]-cloud_header_stamps[0])) + 1 if len(cloud_header_stamps) > 1 else 0,
        "profiles": all_metrics,
    }
    selected = None
    for row in all_metrics:
        if row.get("footprint_0.30_state") == "FREE" and row["configuration_free_component_area_m2"] >= 30 and row["configuration_valid_goal_candidates"] >= 10:
            selected = row["profile"]; break
    if selected is None:
        selected = max(all_metrics, key=lambda r: (r["configuration_free_component_area_m2"], r["configuration_valid_goal_candidates"]))["profile"] if all_metrics else "NONE"
    summary["selected_projection_backend"] = "p12_ground_raytrace_projector_offline_equivalent"
    summary["selected_projection_profile"] = selected
    with open(outdir / "p12_offline_raytrace_summary.json", "w") as f:
        json.dump(summary, f, indent=2, sort_keys=True)
    print(json.dumps(summary, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
