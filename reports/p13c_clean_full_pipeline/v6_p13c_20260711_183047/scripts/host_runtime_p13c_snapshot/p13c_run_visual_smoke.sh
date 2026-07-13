#!/usr/bin/env bash
set -euo pipefail
ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
source "$ROOT/host_runtime/p13c/p13c_env.sh"
rviz2 -d "$ROOT/host_runtime/p13c/rviz/p13c_full_pipeline.rviz"
