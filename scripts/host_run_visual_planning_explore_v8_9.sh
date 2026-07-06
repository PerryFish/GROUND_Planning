#!/usr/bin/env bash
set -Eeuo pipefail
cd /home/nuaa/ZHY/Ground_Explore_v4
exec bash scripts/host_run_nav2_params_fix_rviz_recover_manual_explore_v8_9.sh "$@"
