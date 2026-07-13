#!/usr/bin/env python3
import os
import sys


STATUS = "/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/merge_mapping_analysis/p4_nav2_shadow/logs/compute_path_status.env"


def main():
    if not os.path.exists(STATUS):
        print("compute_path_check=FAIL")
        print("reason=STATUS_FILE_MISSING")
        return 1
    with open(STATUS, "r", encoding="utf-8") as handle:
        content = handle.read()
    print(content, end="")
    values = {}
    for line in content.splitlines():
        if "=" in line:
            key, value = line.split("=", 1)
            values[key] = value
    path_generated = values.get("path_generated", "FAIL")
    crosses = values.get("path_crosses_occupied_cell", "UNKNOWN")
    if path_generated == "PASS" and crosses != "YES":
        print("compute_path_check=PASS")
        return 0
    if path_generated == "PASS":
        print("compute_path_check=PARTIAL_WITH_COLLISION_RISK")
        return 2
    print("compute_path_check=FAIL")
    return 1


if __name__ == "__main__":
    sys.exit(main())
