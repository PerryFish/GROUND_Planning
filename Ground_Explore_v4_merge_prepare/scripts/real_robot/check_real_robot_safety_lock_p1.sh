#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
OUT="${ROOT}/reports/real_robot/P1_REAL_ROBOT_SAFETY_LOCK_CHECK.md"
mkdir -p "${ROOT}/reports/real_robot"

timestamp() { date -Is; }

required=(
  REAL_ROBOT_ACTIVE_CONTROL_CONFIRMED
  HARDWARE_ESTOP_VERIFIED
  CMD_VEL_MUX_VERIFIED
  DEADMAN_SWITCH_VERIFIED
  COLLISION_MONITOR_VERIFIED
)

missing=()
for name in "${required[@]}"; do
  if [ "${!name:-}" != "YES" ]; then
    missing+=("${name}")
  fi
done

active_control_allowed=NO
safety_lock_result=FAIL_CLOSED
if [ "${#missing[@]}" -eq 0 ]; then
  active_control_allowed=YES
  safety_lock_result=PASS
fi

missing_joined=NONE
if [ "${#missing[@]}" -gt 0 ]; then
  missing_joined="$(IFS=,; echo "${missing[*]}")"
fi

cat >"${OUT}" <<EOF
# P1 Real Robot Safety Lock Check

generated_at=$(timestamp)
root=${ROOT}

GROUND_EXPLORE_V4_P1_REAL_ROBOT_SAFETY_LOCK_CHECK
active_control_allowed=${active_control_allowed}
missing_confirmations=${missing_joined}
safety_lock_result=${safety_lock_result}
cmd_vel_published=NO

## Required Confirmations

| variable | required_value | current_value |
|---|---|---|
| REAL_ROBOT_ACTIVE_CONTROL_CONFIRMED | YES | ${REAL_ROBOT_ACTIVE_CONTROL_CONFIRMED:-UNSET} |
| HARDWARE_ESTOP_VERIFIED | YES | ${HARDWARE_ESTOP_VERIFIED:-UNSET} |
| CMD_VEL_MUX_VERIFIED | YES | ${CMD_VEL_MUX_VERIFIED:-UNSET} |
| DEADMAN_SWITCH_VERIFIED | YES | ${DEADMAN_SWITCH_VERIFIED:-UNSET} |
| COLLISION_MONITOR_VERIFIED | YES | ${COLLISION_MONITOR_VERIFIED:-UNSET} |

Default behavior is fail-closed. This script never publishes /cmd_vel.
EOF

cat "${OUT}"
[ "${safety_lock_result}" = "PASS" ] && exit 0 || exit 10
