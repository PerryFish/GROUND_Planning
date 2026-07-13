#!/usr/bin/env python3
import argparse
import csv
from collections import deque
import json
import math
from pathlib import Path

import numpy as np


N4 = ((1, 0), (-1, 0), (0, 1), (0, -1))
N8 = N4 + ((1, 1), (1, -1), (-1, 1), (-1, -1))


def neighbors(x, y, width, height, offsets):
    for dx, dy in offsets:
        nx, ny = x + dx, y + dy
        if 0 <= nx < width and 0 <= ny < height:
            yield nx, ny


def connected_free(grid, start):
    height, width = grid.shape
    connected = np.zeros_like(grid, dtype=bool)
    if start is None or grid[start[1], start[0]] != 0:
        return connected
    queue = deque([start])
    connected[start[1], start[0]] = True
    while queue:
        x, y = queue.popleft()
        for nx, ny in neighbors(x, y, width, height, N4):
            if not connected[ny, nx] and grid[ny, nx] == 0:
                connected[ny, nx] = True
                queue.append((nx, ny))
    return connected


def frontier_mask(grid, connected, offsets):
    height, width = grid.shape
    mask = np.zeros_like(grid, dtype=bool)
    for y, x in np.argwhere(grid < 0):
        if any(connected[ny, nx] for nx, ny in neighbors(x, y, width, height, offsets)):
            mask[y, x] = True
    return mask


def clusters(mask):
    height, width = mask.shape
    visited = np.zeros_like(mask, dtype=bool)
    result = []
    for y, x in np.argwhere(mask):
        if visited[y, x]:
            continue
        queue = deque([(x, y)])
        visited[y, x] = True
        cluster = []
        while queue:
            cx, cy = queue.popleft()
            cluster.append((cx, cy))
            for nx, ny in neighbors(cx, cy, width, height, N8):
                if mask[ny, nx] and not visited[ny, nx]:
                    visited[ny, nx] = True
                    queue.append((nx, ny))
        result.append(cluster)
    return result


def analyze_grid(grid, resolution, origin_x, origin_y, robot_x, robot_y, min_frontier_size):
    height, width = grid.shape
    robot_grid_x = math.floor((robot_x - origin_x) / resolution)
    robot_grid_y = math.floor((robot_y - origin_y) / resolution)
    robot_cell = (robot_grid_x, robot_grid_y) if 0 <= robot_grid_x < width and 0 <= robot_grid_y < height else None
    connected = connected_free(grid, robot_cell)
    frontier4 = frontier_mask(grid, connected, N4)
    frontier8 = frontier_mask(grid, connected, N8)
    grouped = clusters(frontier4)
    cluster_rows = []
    distances = []
    for index, cluster in enumerate(grouped):
        size_cells = len(cluster)
        size_m = size_cells * resolution
        cell_distances = [math.hypot(x - robot_grid_x, y - robot_grid_y) * resolution for x, y in cluster]
        nearest = min(cell_distances)
        farthest = max(cell_distances)
        distances.extend(cell_distances)
        cluster_rows.append({
            "cluster_id": index,
            "size_cells": size_cells,
            "size_m": size_m,
            "nearest_distance_m": nearest,
            "farthest_distance_m": farthest,
            "valid_at_min_size": size_m >= min_frontier_size,
        })
    sizes_cells = [row["size_cells"] for row in cluster_rows]
    sizes_m = [row["size_m"] for row in cluster_rows]
    metrics = {
        "map_width": width,
        "map_height": height,
        "map_resolution": resolution,
        "map_origin_x": origin_x,
        "map_origin_y": origin_y,
        "robot_grid_x": robot_grid_x,
        "robot_grid_y": robot_grid_y,
        "robot_cell_state": "OUT_OF_BOUNDS" if robot_cell is None else ("FREE" if grid[robot_grid_y, robot_grid_x] == 0 else "UNKNOWN" if grid[robot_grid_y, robot_grid_x] < 0 else "OCCUPIED"),
        "free_cell_count": int(np.count_nonzero(grid == 0)),
        "occupied_cell_count": int(np.count_nonzero(grid > 0)),
        "unknown_cell_count": int(np.count_nonzero(grid < 0)),
        "robot_connected_free_cell_count": int(np.count_nonzero(connected)),
        "frontier_cell_count_4_neighbor": int(np.count_nonzero(frontier4)),
        "frontier_cell_count_8_neighbor": int(np.count_nonzero(frontier8)),
        "frontier_cluster_count": len(cluster_rows),
        "frontier_cluster_size_cells_min": min(sizes_cells) if sizes_cells else 0,
        "frontier_cluster_size_cells_max": max(sizes_cells) if sizes_cells else 0,
        "frontier_cluster_size_m_min": min(sizes_m) if sizes_m else 0.0,
        "frontier_cluster_size_m_max": max(sizes_m) if sizes_m else 0.0,
        "valid_frontier_cluster_count_at_0p5m": sum(1 for row in cluster_rows if row["size_m"] >= min_frontier_size),
        "nearest_frontier_distance_m": min(distances) if distances else None,
        "farthest_frontier_distance_m": max(distances) if distances else None,
        "min_frontier_size_m": min_frontier_size,
    }
    return metrics, cluster_rows


def read_last_map(bag_uri, topic):
    import rosbag2_py
    from rclpy.serialization import deserialize_message
    from rosidl_runtime_py.utilities import get_message

    reader = rosbag2_py.SequentialReader()
    reader.open(
        rosbag2_py.StorageOptions(uri=str(bag_uri), storage_id="sqlite3"),
        rosbag2_py.ConverterOptions("cdr", "cdr"),
    )
    topic_types = {item.name: item.type for item in reader.get_all_topics_and_types()}
    if topic not in topic_types:
        raise RuntimeError(f"MAP_TOPIC_NOT_IN_BAG topic={topic}")
    message_type = get_message(topic_types[topic])
    last = None
    while reader.has_next():
        current_topic, data, _ = reader.read_next()
        if current_topic == topic:
            last = deserialize_message(data, message_type)
    if last is None:
        raise RuntimeError(f"MAP_TOPIC_HAS_NO_MESSAGES topic={topic}")
    return last


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--bag", required=True)
    parser.add_argument("--topic", default="/map")
    parser.add_argument("--readiness-json", required=True)
    parser.add_argument("--output-dir", required=True)
    parser.add_argument("--min-frontier-size", type=float, default=0.5)
    args = parser.parse_args()

    readiness = json.loads(Path(args.readiness_json).read_text(encoding="utf-8"))
    message = read_last_map(args.bag, args.topic)
    grid = np.asarray(message.data, dtype=np.int16).reshape((message.info.height, message.info.width))
    metrics, cluster_rows = analyze_grid(
        grid,
        float(message.info.resolution),
        float(message.info.origin.position.x),
        float(message.info.origin.position.y),
        float(readiness["robot_x"]),
        float(readiness["robot_y"]),
        args.min_frontier_size,
    )
    metrics["map_topic"] = args.topic
    metrics["map_stamp_sec"] = float(message.header.stamp.sec) + float(message.header.stamp.nanosec) * 1e-9
    output_dir = Path(args.output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)
    (output_dir / "offline_frontier_audit.json").write_text(json.dumps(metrics, indent=2, sort_keys=True), encoding="utf-8")
    with (output_dir / "offline_frontier_clusters.csv").open("w", newline="", encoding="utf-8") as stream:
        writer = csv.DictWriter(stream, fieldnames=["cluster_id", "size_cells", "size_m", "nearest_distance_m", "farthest_distance_m", "valid_at_min_size"])
        writer.writeheader()
        writer.writerows(cluster_rows)
    print(json.dumps(metrics, indent=2, sort_keys=True))


if __name__ == "__main__":
    main()
