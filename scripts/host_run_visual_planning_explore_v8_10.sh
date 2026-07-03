#!/usr/bin/env bash
set -Eeuo pipefail
cd /home/nuaa/ZHY/Ground_Explore_v4
exec bash scripts/host_run_explore_watchdog_return_home_v8_10.sh "$@"
