#!/usr/bin/env python3
import argparse
import csv
import heapq
import json
import math
from collections import deque
from pathlib import Path

import numpy as np
import yaml


def load_pgm(path: Path):
    with open(path, "rb") as f:
        assert f.readline().strip() == b"P5"
        line = f.readline()
        while line.startswith(b"#"):
            line = f.readline()
        w, h = [int(x) for x in line.split()]
        maxval = int(f.readline())
        data = np.frombuffer(f.read(), dtype=np.uint8).reshape((h, w))
    if maxval != 255:
        raise RuntimeError(f"unsupported maxval {maxval}")
    return np.flipud(data)


def astar(grid, start, goal):
    h, w = grid.shape
    def inb(x, y): return 0 <= x < w and 0 <= y < h
    openq = [(0.0, start)]
    g = {start: 0.0}
    while openq:
        _, cur = heapq.heappop(openq)
        if cur == goal:
            return True, g[cur]
        x, y = cur
        for dx, dy in ((1,0),(-1,0),(0,1),(0,-1),(1,1),(1,-1),(-1,1),(-1,-1)):
            nx, ny = x + dx, y + dy
            if not inb(nx, ny) or grid[ny, nx] != 0:
                continue
            ng = g[cur] + math.hypot(dx, dy)
            if ng < g.get((nx, ny), 1e18):
                g[(nx, ny)] = ng
                heapq.heappush(openq, (ng + math.hypot(goal[0] - nx, goal[1] - ny), (nx, ny)))
    return False, math.inf


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--map-yaml", required=True)
    parser.add_argument("--goals", required=True)
    parser.add_argument("--initial-pose", required=True)
    parser.add_argument("--out-dir", required=True)
    args = parser.parse_args()
    out = Path(args.out_dir)
    info = yaml.safe_load(Path(args.map_yaml).read_text())
    pgm = Path(args.map_yaml).parent / info["image"]
    img = load_pgm(pgm)
    # PGM encoding written by build_fast_livo_projection_map.py: 254 free, 205 unknown, 0 occupied.
    grid = np.full(img.shape, -1, dtype=np.int16)
    grid[img >= 250] = 0
    grid[img <= 10] = 100
    res = float(info["resolution"])
    ox, oy = float(info["origin"][0]), float(info["origin"][1])
    h, w = grid.shape
    pose_vals = {}
    for line in Path(args.initial_pose).read_text().splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            pose_vals[k] = float(v)
    start = (int((pose_vals["x"] - ox) // res), int((pose_vals["y"] - oy) // res))
    def inb(x, y): return 0 <= x < w and 0 <= y < h
    vis = np.zeros((h, w), dtype=bool)
    q = deque()
    if inb(*start) and grid[start[1], start[0]] == 0:
        q.append(start)
        vis[start[1], start[0]] = True
    while q:
        x, y = q.popleft()
        for dx, dy in ((1,0),(-1,0),(0,1),(0,-1)):
            nx, ny = x + dx, y + dy
            if inb(nx, ny) and not vis[ny, nx] and grid[ny, nx] == 0:
                vis[ny, nx] = True
                q.append((nx, ny))

    rows = []
    with open(args.goals, newline="") as f:
        for row in csv.DictReader(f):
            x, y = float(row["x"]), float(row["y"])
            ix, iy = int((x - ox) // res), int((y - oy) // res)
            oob = not inb(ix, iy)
            cell = "OUT_OF_BOUNDS" if oob else ("FREE" if grid[iy, ix] == 0 else "OCCUPIED" if grid[iy, ix] == 100 else "UNKNOWN")
            same_component = (not oob) and bool(vis[iy, ix])
            ok, length_cells = astar(grid, start, (ix, iy)) if same_component else (False, math.inf)
            rows.append({
                "seq": row["seq"],
                "x": x,
                "y": y,
                "cell": cell,
                "out_of_bounds": int(oob),
                "in_occupied": int(cell == "OCCUPIED"),
                "same_free_component": int(same_component),
                "astar_success": int(ok),
                "astar_path_length_m": length_cells * res if math.isfinite(length_cells) else "inf",
            })

    distinct = []
    churn = 0
    prev = None
    for r in rows:
        p = (float(r["x"]), float(r["y"]))
        if prev is not None and math.hypot(p[0] - prev[0], p[1] - prev[1]) > res:
            churn += 1
        prev = p
        if all(math.hypot(p[0] - q[0], p[1] - q[1]) > 1.0 for q in distinct):
            distinct.append(p)

    with open(out / "10_goal_planner_results.csv", "w", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=list(rows[0].keys()) if rows else [
            "seq", "x", "y", "cell", "out_of_bounds", "in_occupied",
            "same_free_component", "astar_success", "astar_path_length_m"])
        writer.writeheader()
        writer.writerows(rows)
    with open(out / "10_goal_churn.csv", "w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(["goal_count", "distinct_goal_count", "goal_churn_count"])
        writer.writerow([len(rows), len(distinct), churn])
    metrics = {
        "explore_frontier_cycle_count": len(rows),
        "explore_distinct_goal_count": len(distinct),
        "explore_valid_goal_count": sum(1 for r in rows if r["cell"] == "FREE" and int(r["same_free_component"])),
        "explore_plannable_goal_count": sum(1 for r in rows if int(r["astar_success"])),
        "explore_goal_churn_count": churn,
        "explore_goal_in_occupied_count": sum(int(r["in_occupied"]) for r in rows),
        "explore_goal_out_of_bounds_count": sum(int(r["out_of_bounds"]) for r in rows),
    }
    (out / "10_explore_shadow_metrics.json").write_text(json.dumps(metrics, indent=2))
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()
