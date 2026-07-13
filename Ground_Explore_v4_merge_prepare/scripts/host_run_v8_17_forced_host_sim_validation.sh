#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
echo "V8.17 has known Ctrl+C RViz keepalive respawn issue."
echo "Please use V8.18 shutdown-safe entrypoint."
if [ "${V8_17_ALLOW_OLD_ENTRYPOINT:-NO}" != "YES" ]; then
  exec bash "${ROOT}/scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh" "$@"
fi
exec bash "${ROOT}/scripts/run_v8_17_forced_host_sim_validation.sh" "$@"
