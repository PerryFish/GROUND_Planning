#!/usr/bin/env bash
set -u
set -o pipefail
cd /home/nuaa/ZHY/Ground_Explore_v4 || exit 2
exec bash scripts/host_run_slam_gate_fix_nav2_manual_explore_v8_2.sh "$@"
