#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
REPORT="${ROOT}/reports/real_robot/P2_SENSOR_ONLY_PREFLIGHT.md"
mkdir -p "${ROOT}/reports/real_robot"

timestamp() { date -Is; }
exists_yesno() { [ -e "$1" ] && echo YES || echo NO; }

TOPIC_CFG="${ROOT}/config/real_robot/p2_sensor_only_topic_mapping.yaml"
FRAMES_CFG="${ROOT}/config/real_robot/p2_sensor_only_expected_frames.yaml"
THRESHOLDS_CFG="${ROOT}/config/real_robot/p2_sensor_only_thresholds.yaml"
P1_TOPIC_CFG="${ROOT}/config/real_robot/real_robot_topic_mapping_template.yaml"
P1_PROFILE="${ROOT}/config/real_robot/generated_real_robot_profile_DRY_RUN.yaml"
SAFETY_LOCK="${ROOT}/scripts/real_robot/check_real_robot_safety_lock_p1.sh"

ros2_available=NO
command -v ros2 >/dev/null 2>&1 && ros2_available=YES

topic_mapping_exists="$(exists_yesno "${TOPIC_CFG}")"
frames_config_exists="$(exists_yesno "${FRAMES_CFG}")"
thresholds_config_exists="$(exists_yesno "${THRESHOLDS_CFG}")"
p1_topic_mapping_exists="$(exists_yesno "${P1_TOPIC_CFG}")"
p1_dry_run_profile_exists="$(exists_yesno "${P1_PROFILE}")"

use_sim_time_false=NO
if [ -r "${TOPIC_CFG}" ] && grep -Eq '^[[:space:]]*use_sim_time:[[:space:]]*false[[:space:]]*$' "${TOPIC_CFG}"; then
  use_sim_time_false=YES
fi
if [ -r "${P1_PROFILE}" ] && ! grep -Eq '^[[:space:]]*use_sim_time:[[:space:]]*false[[:space:]]*$' "${P1_PROFILE}"; then
  use_sim_time_false=NO
fi

active_control_locked=YES
safety_lock_result=NOT_RUN
safety_lock_report="${ROOT}/reports/real_robot/P1_REAL_ROBOT_SAFETY_LOCK_CHECK.md"
if [ -x "${SAFETY_LOCK}" ]; then
  bash "${SAFETY_LOCK}" >/tmp/ground_explore_p2_safety_lock.out 2>&1 || true
  safety_lock_result="$(grep -h '^safety_lock_result=' "${safety_lock_report}" 2>/dev/null | tail -1 | cut -d= -f2- || echo UNKNOWN)"
  allowed="$(grep -h '^active_control_allowed=' "${safety_lock_report}" 2>/dev/null | tail -1 | cut -d= -f2- || echo UNKNOWN)"
  [ "${allowed}" = "YES" ] && active_control_locked=NO
else
  active_control_locked=NO
fi

cmd_vel_publish_allowed=NO
if [ -r "${THRESHOLDS_CFG}" ] && grep -Eq 'cmd_vel_publish_allowed:[[:space:]]*true' "${THRESHOLDS_CFG}"; then
  cmd_vel_publish_allowed=YES
fi

ready_for_sensor_only_runtime_check=NO
p2_preflight=FAIL
if [ "${topic_mapping_exists}" = "YES" ] && [ "${frames_config_exists}" = "YES" ] && [ "${thresholds_config_exists}" = "YES" ] && [ "${use_sim_time_false}" = "YES" ] && [ "${active_control_locked}" = "YES" ] && [ "${cmd_vel_publish_allowed}" = "NO" ]; then
  ready_for_sensor_only_runtime_check=YES
  if [ "${ros2_available}" = "YES" ]; then
    p2_preflight=PASS
  else
    p2_preflight=PARTIAL
  fi
fi

cat >"${REPORT}" <<EOF
# P2 Sensor-Only Preflight

generated_at=$(timestamp)
root=${ROOT}

GROUND_EXPLORE_V4_P2_SENSOR_ONLY_PREFLIGHT
p2_preflight=${p2_preflight}
ros2_available=${ros2_available}
ros_domain_id=${ROS_DOMAIN_ID:-UNSET}
rmw_implementation=${RMW_IMPLEMENTATION:-UNSET}
topic_mapping_exists=${topic_mapping_exists}
frames_config_exists=${frames_config_exists}
thresholds_config_exists=${thresholds_config_exists}
p1_topic_mapping_exists=${p1_topic_mapping_exists}
p1_dry_run_profile_exists=${p1_dry_run_profile_exists}
use_sim_time_false=${use_sim_time_false}
active_control_locked=${active_control_locked}
safety_lock_result=${safety_lock_result}
cmd_vel_publish_allowed=${cmd_vel_publish_allowed}
real_cmd_vel_published=NO
ready_for_sensor_only_runtime_check=${ready_for_sensor_only_runtime_check}

## Notes

- This preflight does not start Gazebo, RViz, Nav2, SLAM, explore_lite, or any driver.
- This preflight does not publish /cmd_vel or /cmd_vel_nav.
- The P1 safety lock is expected to fail closed unless all active-control confirmations are explicitly set.
EOF

cat "${REPORT}"
exit 0
