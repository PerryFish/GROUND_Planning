#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
exec bash "${ROOT}/scripts/run_v8_16_host_terminal_sim_validation.sh" "$@"

