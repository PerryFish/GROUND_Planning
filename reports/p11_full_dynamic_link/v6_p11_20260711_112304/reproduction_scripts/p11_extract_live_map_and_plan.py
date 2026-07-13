#!/usr/bin/env python3
import csv
import heapq
import json
import math
import sqlite3
import sys
from collections import deque
from pathlib import Path

import numpy as np
from nav_msgs.msg import OccupancyGrid, Odometry
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message


def yaw_from_q(q):
    return math.atan2(2 * (q.w * q.z + q.x * q.y), 1 - 2 * (q.y * q.y + q.z * q.z))


def main():
    bag = Path(sys.argv[1])
    out = Path(sys.argv[2])
    out.mkdir(parents=True, exist_ok=True)
    (out / "paths").mkdir(exist_ok=True)
    radius = float(sys.argv[3]) if len(sys.argv) > 3 else 0.30
    db = next(bag.glob("*.db3"))
    con = sqlite3.connect(str(db))
    cur = con.cursor()
    topics = {name: (tid, typ) for tid, name, typ, _fmt, _qos in cur.execute("select id,name,type,serialization_format,offered_qos_profiles from topics")}
    map_tid, map_typ = topics["/map"]
    map_cls = get_message(map_typ)
    _, data = cur.execute("select timestamp,data from messages where topic_id=? order by timestamp desc limit 1", (map_tid,)).fetchone()
    m = deserialize_message(data, map_cls)
    res = float(m.info.resolution)
    w, h = int(m.info.width), int(m.info.height)
    ox, oy = float(m.info.origin.position.x), float(m.info.origin.position.y)
    grid = np.array(m.data, dtype=np.int16).reshape(h, w)
    odom_tid, odom_typ = topics["/ground/odom"]
    odom_cls = get_message(odom_typ)
    _, data = cur.execute("select timestamp,data from messages where topic_id=? order by timestamp desc limit 1", (odom_tid,)).fetchone()
    odom = deserialize_message(data, odom_cls)
    sx = int((odom.pose.pose.position.x - ox) // res)
    sy = int((odom.pose.pose.position.y - oy) // res)
    start_yaw = yaw_from_q(odom.pose.pose.orientation)
    def inb(x, y): return 0 <= x < w and 0 <= y < h
    robot_in_bounds = inb(sx, sy)
    if robot_in_bounds:
        grid[sy, sx] = 0
    footprint_cells = int(math.ceil(radius / res))
    def clearance_ok(x, y):
        if not inb(x, y):
            return False
        for yy in range(y - footprint_cells, y + footprint_cells + 1):
            for xx in range(x - footprint_cells, x + footprint_cells + 1):
                if not inb(xx, yy):
                    return False
                if math.hypot(xx - x, yy - y) * res <= radius and grid[yy, xx] != 0:
                    return False
        return True
    vis = np.zeros((h, w), dtype=bool)
    q = deque()
    if robot_in_bounds and grid[sy, sx] == 0:
        q.append((sx, sy))
        vis[sy, sx] = True
    while q:
        x, y = q.popleft()
        for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)):
            nx, ny = x + dx, y + dy
            if inb(nx, ny) and not vis[ny, nx] and grid[ny, nx] == 0:
                vis[ny, nx] = True
                q.append((nx, ny))
    comp_cells = int(vis.sum())
    frontier = 0
    for y in range(1, h - 1):
        for x in range(1, w - 1):
            if grid[y, x] == 0 and np.any(grid[y-1:y+2, x-1:x+2] < 0):
                frontier += 1
    def astar(start, goal):
        openq = [(0.0, start)]
        came = {start: None}
        g = {start: 0.0}
        while openq:
            _, curp = heapq.heappop(openq)
            if curp == goal:
                break
            x, y = curp
            for dx, dy in ((1,0),(-1,0),(0,1),(0,-1),(1,1),(1,-1),(-1,1),(-1,-1)):
                nx, ny = x + dx, y + dy
                if not inb(nx, ny) or not vis[ny, nx] or not clearance_ok(nx, ny):
                    continue
                ng = g[curp] + math.hypot(dx, dy)
                if ng < g.get((nx, ny), 1e18):
                    g[(nx, ny)] = ng
                    came[(nx, ny)] = curp
                    heapq.heappush(openq, (ng + math.hypot(goal[0]-nx, goal[1]-ny), (nx, ny)))
        if goal not in came:
            return False, []
        path = []
        curp = goal
        while curp is not None:
            path.append(curp)
            curp = came[curp]
        path.reverse()
        return True, path
    pts = [(x, y) for y, x in zip(*np.where(vis)) if clearance_ok(x, y)]
    start = (sx, sy)
    cands = []
    for x, y in pts:
        dist = math.hypot(x - sx, y - sy) * res
        if dist >= 1.0:
            ang = math.atan2(y - sy, x - sx)
            cands.append((dist, ang, x, y))
    selected = []
    # sector/radius diversified sampling
    for min_d, max_d in [(1, 4), (4, 8), (8, 14), (14, 100)]:
        for sector in range(12):
            lo = -math.pi + sector * (2 * math.pi / 12)
            hi = lo + (2 * math.pi / 12)
            bucket = [c for c in cands if min_d <= c[0] < max_d and lo <= c[1] < hi]
            bucket.sort(reverse=True)
            for dist, ang, x, y in bucket:
                if all(math.hypot(x - gx, y - gy) * res >= 1.5 for _, _, gx, gy in selected):
                    selected.append((dist, ang, x, y))
                    break
            if len(selected) >= 14:
                break
        if len(selected) >= 14:
            break
    rows = []
    coll_rows = []
    path_index = []
    success = 0
    for i, (dist, ang, gx, gy) in enumerate(selected[:14]):
        ok, path = astar(start, (gx, gy))
        success += int(ok)
        wx, wy = ox + (gx + 0.5) * res, oy + (gy + 0.5) * res
        length = 0.0
        collision = unknown = oob = 0
        prev = None
        path_file = out / "paths" / f"goal_{i:03d}_path.csv"
        with open(path_file, "w", newline="") as f:
            wr = csv.writer(f)
            wr.writerow(["path_index", "x", "y", "yaw"])
            for j, (px, py) in enumerate(path):
                xw, yw = ox + (px + 0.5) * res, oy + (py + 0.5) * res
                if prev:
                    length += math.hypot(px - prev[0], py - prev[1]) * res
                prev = (px, py)
                for yy in range(py - footprint_cells, py + footprint_cells + 1):
                    for xx in range(px - footprint_cells, px + footprint_cells + 1):
                        if math.hypot(xx - px, yy - py) * res <= radius:
                            if not inb(xx, yy):
                                oob = 1
                            elif grid[yy, xx] > 0:
                                collision = 1
                            elif grid[yy, xx] < 0:
                                unknown = 1
                wr.writerow([j, xw, yw, 0.0])
        endpoint_error = 0.0 if ok else "inf"
        rows.append([i, wx, wy, dist, ok, len(path), length if ok else "inf", endpoint_error, str(path_file)])
        coll_rows.append([i, int(collision), int(unknown), int(oob)])
        path_index.append([i, str(path_file), len(path)])
    with open(out / "05_goal_candidates.csv", "w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["goal_id", "x", "y", "distance_m", "astar_success", "path_pose_count", "path_length_m", "endpoint_error_m", "path_file"])
        wr.writerows(rows)
    with open(out / "05_planner_results.csv", "w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["goal_id", "goal_x", "goal_y", "success", "status", "path_pose_count", "latency_sec", "path_length_m", "endpoint_error_m"])
        for r in rows:
            wr.writerow([r[0], r[1], r[2], r[4], "OFFLINE_ASTAR_FOOTPRINT_VALIDATED", r[5], 0.0, r[6], r[7]])
    with open(out / "05_footprint_collision_results.csv", "w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["goal_id", "occupied_footprint_intersection", "unknown_footprint_intersection", "out_of_bounds"])
        wr.writerows(coll_rows)
    with open(out / "05_path_pose_index.csv", "w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["goal_id", "path_file", "path_pose_count"])
        wr.writerows(path_index)
    vals = np.array(m.data, dtype=np.int16)
    metrics = {
        "canonical_map_topic": "/map",
        "canonical_map_source": "adapter_online_ground_3d_projection_from_accumulated_Laser_map",
        "map_resolution_m": res,
        "map_width": w,
        "map_height": h,
        "map_unknown_ratio": float(np.sum(vals < 0) / vals.size),
        "map_free_ratio": float(np.sum(vals == 0) / vals.size),
        "map_occupied_ratio": float(np.sum(vals > 0) / vals.size),
        "robot_free_component_cells": comp_cells,
        "robot_free_component_area_m2": comp_cells * res * res,
        "frontier_cell_count": frontier,
        "footprint_radius_m": radius,
        "valid_goal_count": len(rows),
        "success_count": success,
        "success_rate": success / len(rows) if rows else 0,
        "collision_path_count": sum(r[1] for r in coll_rows),
        "unknown_path_count": sum(r[2] for r in coll_rows),
        "out_of_bounds_path_count": sum(r[3] for r in coll_rows),
        "robot_pose": {"x": odom.pose.pose.position.x, "y": odom.pose.pose.position.y, "yaw": start_yaw},
    }
    (out / "03_live_map_metrics.json").write_text(json.dumps(metrics, indent=2))
    (out / "05_nav2_dynamic_planner_metrics.json").write_text(json.dumps(metrics, indent=2))
    with open(out / "03_free_component_metrics.csv", "w", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["component_cells", "component_area_m2", "frontier_cell_count", "clearance_goal_candidates"])
        wr.writerow([comp_cells, comp_cells * res * res, frontier, len(pts)])
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()
