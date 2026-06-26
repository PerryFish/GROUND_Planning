#!/usr/bin/env python3
import csv
import math
import re
import subprocess
import sys
import time
from pathlib import Path


def run(cmd, timeout=5):
    return subprocess.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True, timeout=timeout)


def topic_list():
    try:
        return run(["ros2", "topic", "list"], timeout=5).stdout.splitlines()
    except Exception:
        return []


def topic_echo(topic, field=None, timeout_s=5):
    cmd = ["ros2", "topic", "echo", "--once"]
    if field:
        cmd.extend(["--field", field])
    cmd.append(topic)
    try:
        return run(cmd, timeout=timeout_s).stdout
    except Exception:
        return ""


def parse_map_info():
    text = topic_echo("/map", "info", 5)
    width = height = 0
    resolution = 0.0
    m = re.search(r"width:\s*(\d+)", text)
    if m:
        width = int(m.group(1))
    m = re.search(r"height:\s*(\d+)", text)
    if m:
        height = int(m.group(1))
    m = re.search(r"resolution:\s*([0-9.]+)", text)
    if m:
        resolution = float(m.group(1))
    return width, height, resolution


def parse_map_cells():
    text = topic_echo("/map", "data", 5)
    nums = [int(v) for v in re.findall(r"-?\d+", text)]
    unknown = sum(1 for v in nums if v == -1)
    free = sum(1 for v in nums if v == 0)
    occupied = sum(1 for v in nums if v > 0)
    known = free + occupied
    return known, free, occupied, unknown


def parse_odom_xy():
    text = topic_echo("/odom", None, 5)
    xs = re.findall(r"x:\s*(-?[0-9.]+)", text)
    ys = re.findall(r"y:\s*(-?[0-9.]+)", text)
    if xs and ys:
      return float(xs[0]), float(ys[0])
    return None, None


def parse_cmd_vel_nonzero():
    text = topic_echo("/cmd_vel", None, 2)
    nums = [float(v) for v in re.findall(r"[-+]?\d*\.\d+|[-+]?\d+", text)]
    return any(abs(v) > 1e-6 for v in nums)


def main():
    out_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("test-log") / f"v2_benchmark_{int(time.time())}"
    out_dir.mkdir(parents=True, exist_ok=True)
    metrics_csv = out_dir / "metrics.csv"
    summary_md = out_dir / "summary.md"

    headers = [
        "time_sec", "map_width", "map_height", "map_resolution",
        "known_cells", "free_cells", "occupied_cells", "unknown_cells",
        "known_coverage_ratio", "path_length_m", "net_displacement_m",
        "goal_count", "map_update_count", "scan_update_count",
        "cmd_vel_nonzero_count", "nav2_status"
    ]

    start = time.time()
    samples = []
    prev_xy = None
    first_xy = None
    path_length = 0.0
    map_updates = 0
    scan_updates = 0
    cmd_vel_nonzero = 0
    goal_count = 0
    nav2_status = "UNKNOWN"

    for _ in range(60):
        now = time.time()
        width, height, resolution = parse_map_info()
        known, free, occupied, unknown = parse_map_cells()
        x, y = parse_odom_xy()
        if x is not None and y is not None:
            if first_xy is None:
                first_xy = (x, y)
            if prev_xy is not None:
                path_length += math.hypot(x - prev_xy[0], y - prev_xy[1])
            prev_xy = (x, y)

        topics = topic_list()
        if "/map" in topics:
            map_updates += 1
        if "/scan" in topics:
            scan_updates += 1
        if parse_cmd_vel_nonzero():
            cmd_vel_nonzero += 1
        if "/navigate_to_pose" in topics:
            nav2_status = "PRESENT"
            goal_count += 1

        net_displacement = 0.0
        if first_xy is not None and prev_xy is not None:
            net_displacement = math.hypot(prev_xy[0] - first_xy[0], prev_xy[1] - first_xy[1])

        known_ratio = (known / (known + unknown)) if (known + unknown) else 0.0
        samples.append([
            round(now - start, 2), width, height, resolution,
            known, free, occupied, unknown,
            round(known_ratio, 4), round(path_length, 3), round(net_displacement, 3),
            goal_count, map_updates, scan_updates, cmd_vel_nonzero, nav2_status,
        ])
        time.sleep(2)

    with metrics_csv.open("w", newline="") as f:
        writer = csv.writer(f)
        writer.writerow(headers)
        writer.writerows(samples)

    with summary_md.open("w") as f:
        f.write("# V2 Exploration Metrics Summary\n\n")
        f.write(f"- Generated: {time.strftime('%Y-%m-%dT%H:%M:%S%z')}\n")
        f.write(f"- Samples: {len(samples)}\n")
        if samples:
            last = samples[-1]
            f.write(f"- Final known coverage ratio: {last[8]}\n")
            f.write(f"- Final path length m: {last[9]}\n")
            f.write(f"- Final net displacement m: {last[10]}\n")
            f.write(f"- Final nav2 status: {last[15]}\n")

    print(metrics_csv)
    print(summary_md)


if __name__ == "__main__":
    main()
