#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
exec bash "${ROOT}/scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh" "$@"
