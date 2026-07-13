#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/p13_host_env.sh"
source "$SCRIPT_DIR/p13_fast_livo_runtime.env"

SUMMARY_JSON="$REPORT_ROOT/p13_host_runtime_summary.json"
if [ ! -f "$SUMMARY_JSON" ] || ! python3 - "$SUMMARY_JSON" <<'PY'
import json,sys
d=json.load(open(sys.argv[1]))
sys.exit(0 if d.get("explore_forwarded_goal_count",0) >= 3 and d.get("planner_success_count",0) >= 10 else 1)
PY
then
  echo "RAW_NOT_RUN_DERIVED_NAV2_EXPLORE_NOT_PASSED"
  exit 2
fi

TS=$(date +%Y%m%d_%H%M%S)
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13b_explore_and_raw}
REPORT_DIR=${REPORT_DIR:-$REPORT_ROOT/v6_p13b_raw_$TS}
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
CONFIG_DIR="$REPORT_DIR/config"
PID_DIR="$REPORT_DIR/pids"
mkdir -p "$LOG_DIR" "$EVIDENCE_DIR" "$CONFIG_DIR" "$PID_DIR"
printf '%s\n' "$REPORT_DIR" > "$REPORT_ROOT/LATEST_REPORT_PATH.txt"
echo "pid,started,cmdfile" > "$PID_DIR/pid_manifest.csv"
cp "$ROOT/reports/p12_canonical_map_recovery/v6_p12_20260711_142810/validation_config/p12_nav2_safe_planner_params.yaml" "$CONFIG_DIR/p13_nav2_safe_planner_params.yaml"

RATE=${RATE:-0.5}

start_owned() {
  local name="$1"; shift
  local cmdfile="$PID_DIR/${name}.cmd"
  printf '%q ' "$@" > "$cmdfile"
  "$@" > "$LOG_DIR/${name}.log" 2>&1 &
  local pid=$!
  echo "$pid,$(date +%s),$cmdfile" >> "$PID_DIR/pid_manifest.csv"
  echo "$pid"
}

cleanup() { REPORT_DIR="$REPORT_DIR" "$SCRIPT_DIR/p13_stop_owned.sh" || true; }
trap cleanup EXIT INT TERM

start_owned cmd_vel_monitor python3 "$SCRIPT_DIR/tools/p13_cmd_vel_monitor.py" --csv "$EVIDENCE_DIR/cmd_vel_monitor.csv" --json "$EVIDENCE_DIR/cmd_vel_monitor.json" >/dev/null

# shellcheck disable=SC2086
start_owned fast_livo bash -lc "$FAST_LIVO_RUNTIME_COMMAND" >/dev/null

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

start_owned raw_bag_play ros2 bag play "$SOURCE_BAG" --clock --rate "$RATE" --topics /livox/lidar /livox/imu >/dev/null

python3 "$SCRIPT_DIR/tools/p13_readiness_gate.py" --timeout 300 --map-topic /map --global-frame map --robot-frame base_link --footprint-radius 0.30 --output-json "$EVIDENCE_DIR/readiness.json"

start_owned planner_server ros2 run nav2_planner planner_server --ros-args --params-file "$CONFIG_DIR/p13_nav2_safe_planner_params.yaml" >/dev/null
timeout 30 ros2 lifecycle set /planner_server configure > "$LOG_DIR/planner_lifecycle_configure.log" 2>&1 || true
timeout 30 ros2 lifecycle set /planner_server activate > "$LOG_DIR/planner_lifecycle_activate.log" 2>&1 || true

python3 "$SCRIPT_DIR/tools/p13_nav2_online_goal_client.py" --map-topic /map --action-name /compute_path_to_pose --global-frame map --robot-frame base_link --footprint-radius 0.30 --goal-count 5 --results-json "$EVIDENCE_DIR/planner_results.json" --results-csv "$EVIDENCE_DIR/planner_results.csv" --paths-dir "$EVIDENCE_DIR/paths"

start_owned explore_guard python3 "$SCRIPT_DIR/tools/p13_explore_goal_guard.py" --navigate-action /navigate_to_pose --compute-action /compute_path_to_pose --map-topic /map --global-frame map --robot-frame base_link --robot-radius 0.30 --duration 180 --output-dir "$EVIDENCE_DIR" >/dev/null
for i in $(seq 1 120); do
  if ROS2CLI_DISABLE_DAEMON=1 ros2 action list -t 2>/dev/null | grep -q '/navigate_to_pose.*NavigateToPose'; then break; fi
  sleep 0.5
done
start_owned explore_lite ros2 run explore_lite explore --ros-args -p use_sim_time:=true -p robot_base_frame:=base_link -p costmap_topic:=/map -p costmap_updates_topic:=/map_updates -p planner_frequency:=0.2 >/dev/null
sleep 180

"$SCRIPT_DIR/p13_collect_results.sh"
trap - EXIT
cleanup
