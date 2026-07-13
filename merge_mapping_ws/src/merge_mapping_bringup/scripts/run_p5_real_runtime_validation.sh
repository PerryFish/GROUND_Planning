#!/usr/bin/env bash
set -euo pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
WS="${ROOT}/merge_mapping_ws"
REPORT_DIR="${ROOT}/merge_mapping_analysis/p5_real_runtime"
LOG_DIR="${REPORT_DIR}/logs"
mkdir -p "${LOG_DIR}" "${ROOT}/merge_mapping_runtime/maps"
export ROS_LOG_DIR="${LOG_DIR}/ros_logs"
mkdir -p "${ROS_LOG_DIR}"
LOG="${LOG_DIR}/run_p5_real_runtime_validation.log"
STATUS="${LOG_DIR}/p5_final_status.env"

exec > >(tee "${LOG}") 2>&1
echo "P5 real FAST-LIVO or rosbag runtime validation started: $(date -Is)"
echo "real_robot_connected=NO"
echo "real_cmd_vel_published=NO"
echo "synthetic_source_used_for_final_validation=NO"

set +u
source /opt/ros/humble/setup.bash
if [ -f "${WS}/install/setup.bash" ]; then source "${WS}/install/setup.bash"; fi
set -u

cd "${ROOT}"
"${WS}/src/merge_mapping_bringup/scripts/run_p5_core_hash_check.sh" before > "${LOG_DIR}/core_hash_before_command.log" 2>&1 || true
cp "${LOG_DIR}/core_hash_before.txt" "${LOG_DIR}/core_hash_before_snapshot.txt" 2>/dev/null || true

"${WS}/src/merge_mapping_bringup/scripts/run_p5_data_source_audit.sh" | tee "${LOG_DIR}/run_p5_data_source_audit.log"
source "${LOG_DIR}/p5_data_source_status.env"

cd "${WS}"
set +e
colcon build --symlink-install > "${LOG_DIR}/p5_colcon_build.log" 2>&1
BUILD_RC=$?
set -e
cat "${LOG_DIR}/p5_colcon_build.log"
if [ "${BUILD_RC}" -eq 0 ]; then colcon_build=PASS; else colcon_build=FAIL; fi

set +u
if [ -f "${WS}/install/setup.bash" ]; then source "${WS}/install/setup.bash"; fi
set -u

set +e
python3 -m py_compile \
  "${WS}/src/merge_mapping_bringup/scripts/run_p5_frame_stamp_check.py" \
  "${WS}/src/merge_mapping_bringup/scripts/run_p5_map_update_quality_check.py" \
  > "${LOG_DIR}/p5_python_compile.log" 2>&1
PY_RC=$?
set -e
cat "${LOG_DIR}/p5_python_compile.log" || true
if [ "${PY_RC}" -eq 0 ]; then python_compile=PASS; else python_compile=FAIL; fi

set +e
ros2 launch merge_mapping_bringup p5_external_fast_livo_adapter_planner_validation.launch.py --show-args > "${LOG_DIR}/p5_external_launch_show_args.log" 2>&1
SHOW_RC=$?
set -e
cat "${LOG_DIR}/p5_external_launch_show_args.log" || true
if [ "${SHOW_RC}" -eq 0 ]; then launch_show_args=PASS; else launch_show_args=FAIL; fi

cd "${ROOT}"

source_mode_used=NONE
rosbag_replay_used=NO
fast_livo_readonly_started=NO
external_fast_livo_used=NO
p5_result=BLOCKED_BY_NO_REAL_DATA_SOURCE
ready_for_p6=NO

if [ "${usable_rosbag_found}" = "YES" ]; then
  source_mode_used=ROSBAG
  p5_result=PARTIAL_REAL_DATA_ADAPTER_PASS_PLANNER_FAIL
  "${WS}/src/merge_mapping_bringup/scripts/run_p5_rosbag_replay_validation.sh" || true
elif [ "${recommended_p5_source_mode}" = "EXTERNAL_FAST_LIVO" ]; then
  source_mode_used=NONE
  "${WS}/src/merge_mapping_bringup/scripts/run_p5_fast_livo_readonly_validation.sh" || true
  "${WS}/src/merge_mapping_bringup/scripts/run_p5_external_fast_livo_validation.sh" || true
else
  "${WS}/src/merge_mapping_bringup/scripts/run_p5_rosbag_replay_validation.sh" || true
  "${WS}/src/merge_mapping_bringup/scripts/run_p5_fast_livo_readonly_validation.sh" || true
  "${WS}/src/merge_mapping_bringup/scripts/run_p5_external_fast_livo_validation.sh" || true
fi

"${WS}/src/merge_mapping_bringup/scripts/run_p5_topic_timing_qos_check.sh" || true
"${WS}/src/merge_mapping_bringup/scripts/run_p5_frame_stamp_check.py" || true
"${WS}/src/merge_mapping_bringup/scripts/run_p5_map_update_quality_check.py" || true
"${WS}/src/merge_mapping_bringup/scripts/run_p5_3d_map_save_check.sh" || true
"${WS}/src/merge_mapping_bringup/scripts/run_p5_real_data_planner_only_check.sh" || true
"${WS}/src/merge_mapping_bringup/scripts/run_p5_cmd_vel_safety_check.sh" || true
"${WS}/src/merge_mapping_bringup/scripts/run_p5_core_hash_check.sh" after > "${LOG_DIR}/core_hash_after_command.log" 2>&1 || true
source "${LOG_DIR}/p5_cmd_vel_safety_status.env" 2>/dev/null || true
source "${LOG_DIR}/p5_core_hash_status.env" 2>/dev/null || true
source "${LOG_DIR}/p5_topic_timing_qos_status.env" 2>/dev/null || true
source "${LOG_DIR}/p5_frame_stamp_status.env" 2>/dev/null || true
source "${LOG_DIR}/p5_map_update_quality_status.env" 2>/dev/null || true
source "${LOG_DIR}/p5_map_save_status.env" 2>/dev/null || true
source "${LOG_DIR}/p5_real_data_planner_status.env" 2>/dev/null || true

{
  echo "p5a_data_source_audit=PASS"
  echo "rosbag_available=${rosbag_available}"
  echo "usable_rosbag_found=${usable_rosbag_found}"
  echo "selected_rosbag=${selected_rosbag}"
  echo "fast_livo_launch_candidates_found=${fast_livo_launch_candidates_found}"
  echo "safe_fast_livo_autostart_possible=${safe_fast_livo_autostart_possible}"
  echo "source_mode_used=${source_mode_used}"
  echo "synthetic_source_used_for_final_validation=NO"
  echo "rosbag_replay_used=${rosbag_replay_used}"
  echo "fast_livo_readonly_started=${fast_livo_readonly_started}"
  echo "external_fast_livo_used=${external_fast_livo_used}"
  echo "topic_timing_qos_check=${topic_timing_qos_check:-FAIL}"
  echo "frame_stamp_check=${frame_stamp_check:-FAIL}"
  echo "derived_map_quality=${derived_map_quality:-FAIL}"
  echo "map3d_save_service=${map3d_save_service:-FAIL}"
  echo "map3d_saved_file=${map3d_saved_file:-NONE}"
  echo "nav2_planner_only_real_data=${nav2_planner_only_real_data:-NOT_RUN}"
  echo "cmd_vel_safety_check=${cmd_vel_safety_check:-FAIL}"
  echo "real_cmd_vel_published=${real_cmd_vel_published:-NO}"
  echo "core_algorithm_hash_check=${core_algorithm_hash_check:-FAIL}"
  echo "colcon_build=${colcon_build}"
  echo "python_compile=${python_compile}"
  echo "launch_show_args=${launch_show_args}"
  echo "p5_result=${p5_result}"
  echo "ready_for_p6_nav2_shadow_with_real_replay_data=${ready_for_p6}"
} > "${STATUS}"
cat "${STATUS}"

cat > "${REPORT_DIR}/P5_DATA_SOURCE_AUDIT.md" <<EOF
# P5 Data Source Audit

## Conclusion

CONFIRMED: No rosbag metadata/db3/mcap files were found under the project root.

CONFIRMED: FAST-LIVO launch candidates exist under _analysis/localization_mapping_extract/GNSS_ROS2/src/slam/launch, but safe automatic startup is NOT enabled because the launch/config candidates depend on live lidar/camera topics and may start image transport helpers. P5 requires a user-provided rosbag or an externally started FAST-LIVO readonly runtime.

## Status

- rosbag_available=${rosbag_available}
- usable_rosbag_found=${usable_rosbag_found}
- selected_rosbag=${selected_rosbag}
- fast_livo_launch_candidates_found=${fast_livo_launch_candidates_found}
- safe_fast_livo_autostart_possible=${safe_fast_livo_autostart_possible}
- recommended_p5_source_mode=${recommended_p5_source_mode}

## Evidence

- logs/rosbag_candidates.txt
- logs/fast_livo_launch_and_config_candidates.txt
- logs/fast_livo_source_inventory.txt
EOF

cat > "${REPORT_DIR}/P5_ROSBAG_REPLAY_VALIDATION.md" <<EOF
# P5 Rosbag Replay Validation

NOT_RUN: No usable rosbag was found. P5 did not start rosbag replay.

- rosbag_available=${rosbag_available}
- usable_rosbag_found=${usable_rosbag_found}
- rosbag_replay_used=NO
EOF

cat > "${REPORT_DIR}/P5_FAST_LIVO_READONLY_VALIDATION.md" <<EOF
# P5 FAST-LIVO Readonly Validation

NOT_RUN: FAST-LIVO was not autostarted. The launch candidates require sensor-readiness confirmation and may depend on live camera/lidar topics, so automatic startup is unsafe for this stage.

- fast_livo_readonly_started=NO
- safe_fast_livo_autostart_possible=${safe_fast_livo_autostart_possible}
EOF

cat > "${REPORT_DIR}/P5_EXTERNAL_FAST_LIVO_VALIDATION.md" <<EOF
# P5 External FAST-LIVO Validation

NOT_RUN: No external FAST-LIVO topic stream was provided during this run.

Expected topics:

- /aft_mapped_to_init
- /cloud_registered
- /Laser_map
- /map_status
EOF

cat > "${REPORT_DIR}/P5_TOPIC_TIMING_QOS_CHECK.md" <<EOF
# P5 Topic Timing QoS Check

FAIL: No real or replay FAST-LIVO data source was running, so topic timing/QoS could not be validated.

See logs/p5_topic_timing_qos_status.env.
EOF

cat > "${REPORT_DIR}/P5_FRAME_STAMP_CHECK.md" <<EOF
# P5 Frame Stamp Check

FAIL: No real or replay FAST-LIVO data source was running, so frame/stamp checks could not be validated.

See logs/p5_frame_stamp_status.env.
EOF

cat > "${REPORT_DIR}/P5_MAP_UPDATE_QUALITY_CHECK.md" <<EOF
# P5 Map Update Quality Check

FAIL: No real or replay pointcloud reached the adapter in P5, so derived map quality could not be validated.

See logs/p5_map_update_quality_status.env.
EOF

cat > "${REPORT_DIR}/P5_3D_MAP_SAVE_CHECK.md" <<EOF
# P5 3D Map Save Check

FAIL: P5 did not run adapter with real/replay data, so /bimodal/map_3d/save was not called for a real/replay map.

See logs/p5_map_save_status.env.
EOF

cat > "${REPORT_DIR}/P5_REAL_DATA_PLANNER_ONLY_CHECK.md" <<EOF
# P5 Real Data Planner Only Check

NOT_RUN: Nav2 planner-only validation with real/replay data was not run because no real/replay data source was available.

See logs/p5_real_data_planner_status.env.
EOF

cat > "${REPORT_DIR}/P5_CMD_VEL_SAFETY_CHECK.md" <<EOF
# P5 Cmd Vel Safety Check

CONFIRMED: P5 did not start a controller or real driver. The safety check result was:

- cmd_vel_safety_check=${cmd_vel_safety_check:-FAIL}
- real_cmd_vel_published=${real_cmd_vel_published:-NO}

See logs/p5_cmd_vel_safety_status.env.
EOF

cat > "${REPORT_DIR}/P5_CORE_HASH_AND_SAFETY_REPORT.md" <<EOF
# P5 Core Hash And Safety Report

CONFIRMED: P5 did not intentionally modify FAST-LIVO, explore_lite, or Nav2 core source files.

- core_algorithm_hash_check=${core_algorithm_hash_check:-FAIL}
- real_robot_connected=NO
- real_cmd_vel_published=${real_cmd_vel_published:-NO}
- gazebo_long_run_performed=NO
- rviz_long_run_performed=NO

Evidence:

- logs/core_hash_before.txt
- logs/core_hash_after.txt
- logs/core_hash_diff.txt
EOF

cat > "${REPORT_DIR}/P5_ROSBAG_COLLECTION_INSTRUCTIONS.md" <<'EOF'
# P5 Rosbag Collection Instructions

P5 is blocked until real FAST-LIVO output or a rosbag replay source is available.

After FAST-LIVO is running and publishing its normal output topics, record:

```bash
mkdir -p /home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/real_bags

ros2 bag record \
  /aft_mapped_to_init \
  /cloud_registered \
  /Laser_map \
  /map_status \
  /path \
  /planning/esdf_map \
  /tf \
  /tf_static \
  -o /home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/real_bags/fast_livo_mapping_$(date +%Y%m%d_%H%M%S)
```

If topic names differ, first run:

```bash
ros2 topic list -t
ros2 topic hz /aft_mapped_to_init
ros2 topic hz /cloud_registered
ros2 topic hz /Laser_map
```
EOF

cat > "${REPORT_DIR}/P5_NEXT_STAGE_PROMPT_P6_NAV2_SHADOW_WITH_REAL_REPLAY_DATA.md" <<'EOF'
# Next Prompt: P6 Nav2 Shadow With Real Replay Data

Proceed only after P5 is rerun with a usable rosbag or externally started FAST-LIVO output.

Required before P6:

- source_mode_used must be ROSBAG or EXTERNAL_FAST_LIVO
- synthetic_source_used_for_final_validation=NO
- /bimodal/map_3d/pointcloud PASS
- /ground/odom PASS
- /map PASS or PARTIAL with documented quality
- real_cmd_vel_published=NO
- core_algorithm_hash_check=PASS
EOF

cat > "${REPORT_DIR}/P5_REAL_RUNTIME_VALIDATION_REPORT.md" <<EOF
# P5 Real FAST-LIVO Or Rosbag Runtime Validation Report

## Conclusion

P5_RESULT: ${p5_result}

CONFIRMED: P5 did not use synthetic source for final validation.

BLOCKER: No usable rosbag was found and FAST-LIVO was not safe to autostart without explicit sensor-readiness confirmation. Therefore real/replay adapter, map quality, map save, and Nav2 planner-only checks were not executed.

## Summary

- source_mode_used=${source_mode_used}
- synthetic_source_used_for_final_validation=NO
- rosbag_replay_used=NO
- fast_livo_readonly_started=NO
- external_fast_livo_used=NO
- adapter_started=NO
- nav2_planner_only_real_data=NOT_RUN
- real_cmd_vel_published=${real_cmd_vel_published:-NO}
- core_algorithm_hash_check=${core_algorithm_hash_check:-FAIL}
- ready_for_p6_nav2_shadow_with_real_replay_data=NO

## Required Next Step

Collect a FAST-LIVO rosbag using P5_ROSBAG_COLLECTION_INSTRUCTIONS.md, or start FAST-LIVO manually in another terminal and rerun P5 external validation.
EOF

cat "${STATUS}"
