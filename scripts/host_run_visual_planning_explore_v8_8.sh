#!/usr/bin/env bash
set -Eeuo pipefail
cd /home/nuaa/ZHY/Ground_Explore_v4
exec bash scripts/host_run_nav2_nonblocking_lifecycle_manual_explore_v8_8.sh "$@"
