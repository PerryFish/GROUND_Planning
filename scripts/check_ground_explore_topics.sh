#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
LOG_DIR="${WORKSPACE_ROOT}/test-log/latest"
OUT="${LOG_DIR}/topic_check.md"
mkdir -p "${LOG_DIR}"
source "${WORKSPACE_ROOT}/scripts/env_ground_explore.sh" >/dev/null

run_md() {
  local title="$1"
  shift
  {
    printf '\n## %s\n```bash\n' "${title}"
    printf '%q ' "$@"
    printf '\n```\n\n```text\n'
    "$@" 2>&1 || true
    printf '\n```\n'
  } >>"${OUT}"
}

: >"${OUT}"
printf '# Ground Explore Topic Check\n\nGenerated: %s\n\n' "$(date -Is)" >>"${OUT}"

run_md "ros2 node list" ros2 node list
run_md "ros2 topic list" ros2 topic list
run_md "ros2 action list" ros2 action list

{
  printf '\n## Required Topic Presence\n\n'
  for topic in /map /scan /odom /tf /tf_static /cmd_vel /explore/frontiers; do
    if ros2 topic list | grep -Fxq "${topic}"; then
      printf -- '- `%s`: PASS\n' "${topic}"
    else
      printf -- '- `%s`: FAIL\n' "${topic}"
    fi
  done
  printf '\n## Frontier/Explore Topic Discovery\n\n'
  ros2 topic list | grep -E 'frontier|explore|marker|status' || true
  printf '\n\n## Required Action Presence\n\n'
  if ros2 action list | grep -Fxq /navigate_to_pose; then
    printf -- '- `/navigate_to_pose`: PASS\n'
  else
    printf -- '- `/navigate_to_pose`: FAIL\n'
  fi
} >>"${OUT}"

run_md "sample /map" timeout 8s ros2 topic echo --once /map
run_md "sample /odom" timeout 8s ros2 topic echo --once /odom
run_md "sample /scan" timeout 8s ros2 topic echo --once /scan
run_md "sample /explore/frontiers" timeout 8s ros2 topic echo --once /explore/frontiers
run_md "sample /explore/status" timeout 8s ros2 topic echo --once /explore/status

echo "${OUT}"
