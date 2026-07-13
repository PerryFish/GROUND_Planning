#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
export VISUAL=${VISUAL:-1}
export RATE=${RATE:-0.5}
export P13I_DIAGNOSTIC=${P13I_DIAGNOSTIC:-1}
export EXPLORE_OBSERVATION_SEC=${EXPLORE_OBSERVATION_SEC:-300}
export EXPLORE_HEARTBEAT_SEC=${EXPLORE_HEARTBEAT_SEC:-5}
export SMOKE_TOTAL_WALL_TIMEOUT_SEC=${SMOKE_TOTAL_WALL_TIMEOUT_SEC:-480}
export CLEANUP_TIMEOUT_SEC=${CLEANUP_TIMEOUT_SEC:-30}

printf 'P13W_DEPLOYMENT_SHADOW=PLANNER_ONLY\n'
printf 'controller_server=DISABLED\nbt_navigator_control=DISABLED\nnonzero_cmd_vel=FORBIDDEN\n'
exec timeout --signal=INT --kill-after=30s "$((SMOKE_TOTAL_WALL_TIMEOUT_SEC + 60))s" \
  bash "$ROOT/host_runtime/p13c/p13c_run_clean_smoke.sh"
