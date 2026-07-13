#!/usr/bin/env bash
set -u
set -o pipefail
cd /home/nuaa/ZHY/Ground_Explore_v4 || exit 2
exec bash scripts/host_run_stable_lock_rviz_nav2_explore_v8_1.sh "$@"
