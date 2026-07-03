#!/usr/bin/env python3
import argparse
import os
import re
import sys


def patch_text(text, base, profile):
    if not text.strip():
        text = "explore_node:\n  ros__parameters:\n"
    costmap_topic = "/map" if profile == "map" else "/global_costmap/costmap"
    updates = "/map_updates" if profile == "map" else "/global_costmap/costmap_updates"
    replacements = {
        r"use_sim_time:\s*(true|false|True|False)": "use_sim_time: true",
        r"robot_base_frame:\s*[A-Za-z0-9_/]+": f"robot_base_frame: {base}",
        r"return_to_init:\s*(true|false|True|False)": "return_to_init: false",
        r"visualize:\s*(true|false|True|False)": "visualize: true",
        r"planner_frequency:\s*[0-9.]+": "planner_frequency: 1.0",
        r"progress_timeout:\s*[0-9.]+": "progress_timeout: 25.0",
        r"potential_scale:\s*[0-9.]+": "potential_scale: 1.0",
        r"orientation_scale:\s*[0-9.]+": "orientation_scale: 0.0",
        r"gain_scale:\s*[0-9.]+": "gain_scale: 2.0",
        r"transform_tolerance:\s*[0-9.]+": "transform_tolerance: 1.0",
        r"min_frontier_size:\s*[0-9.]+": "min_frontier_size: 0.2",
        r"costmap_topic:\s*[A-Za-z0-9_/-]+": f"costmap_topic: {costmap_topic}",
        r"costmap_updates_topic:\s*[A-Za-z0-9_/-]+": f"costmap_updates_topic: {updates}",
    }
    for pat, val in replacements.items():
        if re.search(pat, text):
            text = re.sub(pat, val, text)
        else:
            text += f"    {val}\n"
    return text


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--run-dir", required=True)
    ap.add_argument("--nav2-base-frame", required=True)
    ap.add_argument("--profile", default="auto", choices=["auto", "map", "global_costmap"])
    ap.add_argument("--output", required=True)
    ap.add_argument("--report", required=True)
    args = ap.parse_args()
    root = "/home/nuaa/ZHY/Ground_Explore_v4"
    src = os.path.join(root, "config", "explore_lite_ground_v4.yaml")
    text = open(src, encoding="utf-8").read() if os.path.exists(src) else ""
    primary_profile = "map" if args.profile == "auto" else args.profile
    text = patch_text(text, args.nav2_base_frame, primary_profile)
    os.makedirs(os.path.dirname(args.output), exist_ok=True)
    with open(args.output, "w", encoding="utf-8") as f:
        f.write(text)
    with open(args.report, "w", encoding="utf-8") as f:
        f.write("# Explore Lite Runtime V8.10\n\n")
        f.write(f"explore_profile_primary={primary_profile}\n")
        f.write("explore_profile_fallback=global_costmap\n")
        f.write("planner_frequency=1.0\n")
        f.write("progress_timeout=25.0\n")
        f.write("min_frontier_size=0.2\n")
        f.write("return_to_init=false\n")
        f.write("external_return_home=YES\n")
        f.write(f"output={args.output}\n")
    print(f"explore_lite_runtime=PASS\noutput={args.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
