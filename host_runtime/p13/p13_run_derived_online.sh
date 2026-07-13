#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/p13_host_env.sh"

TS=$(date +%Y%m%d_%H%M%S)
REPORT_DIR=${REPORT_DIR:-$REPORT_ROOT/v6_p13_derived_$TS}
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
CONFIG_DIR="$REPORT_DIR/config"
PID_DIR="$REPORT_DIR/pids"
PATH_DIR="$EVIDENCE_DIR/paths"
mkdir -p "$LOG_DIR" "$EVIDENCE_DIR" "$CONFIG_DIR" "$PID_DIR" "$PATH_DIR"
printf '%s\n' "$REPORT_DIR" > "$REPORT_ROOT/LATEST_REPORT_PATH.txt"
cp "$ROOT/config/p13_fastdds_udp_only.xml" "$CONFIG_DIR/p13_fastdds_udp_only.xml"
cp "$ROOT/reports/p12_canonical_map_recovery/v6_p12_20260711_142810/validation_config/p12_nav2_safe_planner_params.yaml" "$CONFIG_DIR/p13_nav2_safe_planner_params.yaml"
echo "pid,started,cmdfile" > "$PID_DIR/pid_manifest.csv"

RATE=${RATE:-0.5}
P13_DERIVED_EVIDENCE_BAG=${P13_DERIVED_EVIDENCE_BAG:-$ROOT/derived_rosbags/rosbag2_v6_p13_online_evidence_$TS}

start_owned() {
  local name="$1"; shift
  local cmdfile="$PID_DIR/${name}.cmd"
  printf '%q ' "$@" > "$cmdfile"
  "$@" > "$LOG_DIR/${name}.log" 2>&1 &
  local pid=$!
  echo "$pid,$(date +%s),$cmdfile" >> "$PID_DIR/pid_manifest.csv"
  echo "$pid"
}

cleanup() {
  REPORT_DIR="$REPORT_DIR" "$SCRIPT_DIR/p13_stop_owned.sh" || true
}
trap cleanup EXIT INT TERM

start_owned cmd_vel_monitor python3 "$SCRIPT_DIR/tools/p13_cmd_vel_monitor.py" \
  --csv "$EVIDENCE_DIR/cmd_vel_monitor.csv" \
  --json "$EVIDENCE_DIR/cmd_vel_monitor.json" >/dev/null

start_owned ground_tf_bridge ros2 run ground_mapping_bridge ground_tf_bridge_node --ros-args \
  -p use_sim_time:=true \
  -p native_odom_topic:=/aft_mapped_to_init \
  -p publish_ground_odom_topic:=/ground/odom \
  -p publish_compat_odom_topic:=/odom \
  -p compat_map_frame:=map \
  -p compat_odom_frame:=odom \
  -p compat_base_frame:=base_link >/dev/null

start_owned p12_projector ros2 run p12_canonical_map_tools p12_ground_raytrace_projector --ros-args \
  -p use_sim_time:=true \
  -p cloud_topic:=/cloud_registered \
  -p odom_topic:=/ground/odom \
  -p map_topic:=/map \
  -p debug_map_topic:=/p12/map \
  -p map_frame:=map \
  -p resolution:=0.20 \
  -p origin_x:=-28.8 \
  -p origin_y:=-28.8 \
  -p width_m:=54.0 \
  -p height_m:=55.6 \
  -p point_stride:=6 \
  -p max_ray_range:=20.0 \
  -p height_mode:=global \
  -p obstacle_z_min:=0.10 \
  -p obstacle_z_max:=1.80 \
  -p minimum_observations:=2 \
  -p metrics_csv:="$EVIDENCE_DIR/projector_metrics.csv" >/dev/null

start_owned evidence_recorder ros2 bag record -o "$P13_DERIVED_EVIDENCE_BAG" \
  /map /p12/map /p12/projection_status /ground/odom /odom /tf /tf_static /p13/planner_paths >/dev/null

start_owned bag_play ros2 bag play "$FAST_LIVO_BAG" --clock --rate "$RATE" --topics \
  /aft_mapped_to_init /cloud_registered /tf /tf_static /path >/dev/null

python3 "$SCRIPT_DIR/tools/p13_readiness_gate.py" \
  --timeout 240 \
  --map-topic /map \
  --global-frame map \
  --robot-frame base_link \
  --footprint-radius 0.30 \
  --output-json "$EVIDENCE_DIR/readiness.json" | tee "$LOG_DIR/readiness_gate.stdout"

ROS2CLI_DISABLE_DAEMON=1 ros2 topic info /map --verbose > "$EVIDENCE_DIR/map_qos_runtime.txt" 2>&1 || true

start_owned planner_server ros2 run nav2_planner planner_server --ros-args --params-file "$CONFIG_DIR/p13_nav2_safe_planner_params.yaml" >/dev/null
timeout 30 ros2 lifecycle set /planner_server configure > "$LOG_DIR/planner_lifecycle_configure.log" 2>&1 || true
timeout 30 ros2 lifecycle set /planner_server activate > "$LOG_DIR/planner_lifecycle_activate.log" 2>&1 || true
ros2 lifecycle get /planner_server > "$EVIDENCE_DIR/planner_lifecycle_state.txt" 2>&1 || true
ros2 param dump /global_costmap/global_costmap > "$EVIDENCE_DIR/global_costmap_params.yaml" 2>&1 || true

python3 "$SCRIPT_DIR/tools/p13_nav2_online_goal_client.py" \
  --map-topic /map \
  --action-name /compute_path_to_pose \
  --global-frame map \
  --robot-frame base_link \
  --footprint-radius 0.30 \
  --goal-count 10 \
  --results-json "$EVIDENCE_DIR/planner_results.json" \
  --results-csv "$EVIDENCE_DIR/planner_results.csv" \
  --paths-dir "$PATH_DIR"

planner_success=$(python3 - <<PY
import json
d=json.load(open('$EVIDENCE_DIR/planner_results.json'))
print(1 if d.get('valid_goal_count',0)>=10 and d.get('success_rate',0)>=0.9 else 0)
PY
)

if [ "$planner_success" = "1" ]; then
  start_owned explore_guard python3 "$SCRIPT_DIR/tools/p13_explore_goal_guard.py" \
    --navigate-action /navigate_to_pose \
    --compute-action /compute_path_to_pose \
    --duration 150 \
    --hold-sec 5.0 \
    --results-json "$EVIDENCE_DIR/explore_guard_results.json" >/dev/null
  if ros2 pkg executables explore_lite >/dev/null 2>&1; then
    start_owned explore_lite ros2 run explore_lite explore --ros-args -p use_sim_time:=true -p robot_base_frame:=base_link -p global_frame:=map >/dev/null || true
  fi
  sleep 150
fi

wait "$(awk -F, '/bag_play/ {print $1}' "$PID_DIR/pid_manifest.csv" | tail -1)" || true
sleep 5

"$SCRIPT_DIR/p13_collect_results.sh"
trap - EXIT
cleanup
