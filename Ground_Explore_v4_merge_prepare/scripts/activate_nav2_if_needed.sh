#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"
OUT="${LOG_DIR}/activate_nav2_if_needed.md"
mkdir -p "${LOG_DIR}"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore.sh" >/dev/null 2>&1 || true

nodes=(/controller_server /planner_server /behavior_server /bt_navigator /waypoint_follower)

{
  echo "# Ground Explore V4 Activate Nav2 If Needed"
  echo
  echo "Generated: $(date -Iseconds)"
  echo
  echo "## Lifecycle Before"
} >"${OUT}"

all_active="PASS"
for n in "${nodes[@]}"; do
  state="$(timeout 5 ros2 lifecycle get "${n}" 2>&1 || true)"
  {
    echo
    echo "### ${n}"
    echo '```text'
    printf '%s\n' "${state}"
    echo '```'
  } >>"${OUT}"
  printf '%s\n' "${state}" | grep -Eiq "active" || all_active="FAIL"
done

if [ "${all_active}" = "FAIL" ]; then
  {
    echo
    echo "## One-shot Configure/Activate Attempts"
    echo '```text'
  } >>"${OUT}"
  for n in "${nodes[@]}"; do
    timeout 8 ros2 lifecycle set "${n}" configure 2>&1 || true
    timeout 8 ros2 lifecycle set "${n}" activate 2>&1 || true
  done >>"${OUT}"
  echo '```' >>"${OUT}"
fi

all_active_after="PASS"
{
  echo
  echo "## Lifecycle After"
} >>"${OUT}"
for n in "${nodes[@]}"; do
  state="$(timeout 5 ros2 lifecycle get "${n}" 2>&1 || true)"
  {
    echo
    echo "### ${n}"
    echo '```text'
    printf '%s\n' "${state}"
    echo '```'
  } >>"${OUT}"
  printf '%s\n' "${state}" | grep -Eiq "active" || all_active_after="FAIL"
done

{
  echo
  echo "nav2_lifecycle_active_before=${all_active}"
  echo "nav2_lifecycle_active_after=${all_active_after}"
} >>"${OUT}"

echo "${OUT}"
