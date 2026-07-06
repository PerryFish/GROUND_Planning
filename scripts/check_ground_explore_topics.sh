#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
OUT="${LOG_DIR}/topic_check.md"

mkdir -p "${LOG_DIR}"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >/dev/null 2>&1

{
  echo "# Ground Explore V4 Topic Check"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "## Commands"
  echo
  echo '```bash'
  echo "ros2 node list"
  echo "ros2 topic list"
  echo "ros2 action list"
  echo "ros2 service list | grep lifecycle"
  echo "timeout 5 ros2 topic echo /map --once"
  echo "timeout 5 ros2 topic echo /odom --once"
  echo "timeout 5 ros2 topic echo /scan --once"
  echo "timeout 5 ros2 topic echo /cmd_vel --once"
  echo "timeout 5 ros2 topic echo /explore/frontiers --once"
  echo '```'
  echo
  echo "## Nodes"
  echo '```text'
  timeout 10 ros2 node list 2>&1 || true
  echo '```'
  echo
  echo "## Topics"
  echo '```text'
  topics="$(timeout 10 ros2 topic list 2>&1 || true)"
  echo "${topics}"
  echo '```'
  echo
  echo "## Actions"
  echo '```text'
  actions="$(timeout 10 ros2 action list 2>&1 || true)"
  echo "${actions}"
  echo '```'
  echo
  echo "## Lifecycle Services"
  echo '```text'
  timeout 10 ros2 service list 2>&1 | grep lifecycle || true
  echo '```'
  echo
  echo "## Required Topic Presence"
  for t in /map /scan /odom /tf /tf_static /cmd_vel /explore/frontiers explore/frontiers; do
    if printf '%s\n' "${topics}" | grep -Fxq "${t}"; then
      echo "- ${t}=PASS"
    else
      echo "- ${t}=FAIL"
    fi
  done
  echo
  echo "## Required Action Presence"
  if printf '%s\n' "${actions}" | grep -Fxq "/navigate_to_pose"; then
    echo "- /navigate_to_pose=PASS"
  else
    echo "- /navigate_to_pose=FAIL"
  fi
  echo
  echo "## Topic Samples"
  for t in /map /odom /scan /cmd_vel /explore/frontiers; do
    echo
    echo "### ${t}"
    echo '```text'
    timeout 5 ros2 topic echo "${t}" --once 2>&1 || true
    echo '```'
  done
  echo
  echo "## Frontier Marker Search"
  echo '```text'
  printf '%s\n' "${topics}" | grep -Ei "frontier|marker|explore" || true
  echo '```'
} >"${OUT}"

echo "${OUT}"
