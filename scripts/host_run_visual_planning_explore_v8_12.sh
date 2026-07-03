#!/usr/bin/env bash
set -Eeuo pipefail
cd /home/nuaa/ZHY/Ground_Explore_v4
exec bash scripts/host_run_graph_quarantine_robust_gazebo_fast_explore_v8_12.sh "$@"
