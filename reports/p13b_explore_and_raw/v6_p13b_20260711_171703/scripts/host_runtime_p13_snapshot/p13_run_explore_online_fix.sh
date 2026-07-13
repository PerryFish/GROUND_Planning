#!/usr/bin/env bash
set -euo pipefail
SCRIPT_DIR=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
source "$SCRIPT_DIR/p13_host_env.sh"

MODE=${MODE:-smoke}
RATE=${RATE:-0.5}
TS=$(date +%Y%m%d_%H%M%S)
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13b_explore_and_raw}
REPORT_DIR=${REPORT_DIR:-$REPORT_ROOT/v6_p13b_${MODE}_$TS}
LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
CONFIG_DIR="$REPORT_DIR/config"
PID_DIR="$REPORT_DIR/pids"
mkdir -p "$LOG_DIR" "$EVIDENCE_DIR" "$CONFIG_DIR" "$PID_DIR"
printf '%s\n' "$REPORT_DIR" > "$REPORT_ROOT/LATEST_REPORT_PATH.txt"
echo "pid,started,cmdfile" > "$PID_DIR/pid_manifest.csv"
cp "$ROOT/reports/p12_canonical_map_recovery/v6_p12_20260711_142810/validation_config/p12_nav2_safe_planner_params.yaml" "$CONFIG_DIR/p13_nav2_safe_planner_params.yaml"

if [ "$MODE" = "full" ]; then
  BAG_TIMEOUT_SEC=0
  GUARD_DURATION=900
else
  BAG_TIMEOUT_SEC=${BAG_TIMEOUT_SEC:-300}
  GUARD_DURATION=180
fi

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

REPORT_DIR="$REPORT_DIR" "$SCRIPT_DIR/p13_stop_owned.sh" || true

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

start_owned evidence_recorder ros2 bag record -o "$ROOT/derived_rosbags/rosbag2_v6_p13b_explore_evidence_$TS" \
  /map /p12/map /p12/projection_status /ground/odom /odom /tf /tf_static \
  /p13/explore/raw_goal /p13/explore/forwarded_goal /p13/explore/rejected_goal /p13/explore/status /p13/explore/path >/dev/null

if [ "$BAG_TIMEOUT_SEC" = "0" ]; then
  start_owned bag_play ros2 bag play "$FAST_LIVO_BAG" --clock --rate "$RATE" --topics \
    /aft_mapped_to_init /cloud_registered /tf /tf_static /path >/dev/null
else
  start_owned bag_play timeout "$BAG_TIMEOUT_SEC" ros2 bag play "$FAST_LIVO_BAG" --clock --rate "$RATE" --topics \
    /aft_mapped_to_init /cloud_registered /tf /tf_static /path >/dev/null
fi

python3 "$SCRIPT_DIR/tools/p13_readiness_gate.py" \
  --timeout 240 \
  --map-topic /map \
  --global-frame map \
  --robot-frame base_link \
  --footprint-radius 0.30 \
  --output-json "$EVIDENCE_DIR/readiness.json"

start_owned planner_server ros2 run nav2_planner planner_server --ros-args --params-file "$CONFIG_DIR/p13_nav2_safe_planner_params.yaml" >/dev/null
timeout 30 ros2 lifecycle set /planner_server configure > "$LOG_DIR/planner_lifecycle_configure.log" 2>&1 || true
timeout 30 ros2 lifecycle set /planner_server activate > "$LOG_DIR/planner_lifecycle_activate.log" 2>&1 || true

for i in $(seq 1 120); do
  if ROS2CLI_DISABLE_DAEMON=1 ros2 action list -t 2>/dev/null | grep -q '/compute_path_to_pose.*ComputePathToPose'; then
    date +%s > "$EVIDENCE_DIR/planner_action_ready_time.txt"
    break
  fi
  sleep 0.5
done

start_owned explore_guard python3 "$SCRIPT_DIR/tools/p13_explore_goal_guard.py" \
  --navigate-action /navigate_to_pose \
  --compute-action /compute_path_to_pose \
  --map-topic /map \
  --global-frame map \
  --robot-frame base_link \
  --robot-radius 0.30 \
  --maximum-relocation-radius 2.0 \
  --minimum-goal-hold-time 5.0 \
  --duration "$GUARD_DURATION" \
  --output-dir "$EVIDENCE_DIR" >/dev/null

for i in $(seq 1 120); do
  if ROS2CLI_DISABLE_DAEMON=1 ros2 action list -t 2>/dev/null | grep -q '/navigate_to_pose.*NavigateToPose'; then
    date +%s > "$EVIDENCE_DIR/guard_action_ready_time.txt"
    break
  fi
  sleep 0.5
done

if [ ! -f "$EVIDENCE_DIR/guard_action_ready_time.txt" ]; then
  echo "GUARD_ACTION_NOT_READY" | tee "$EVIDENCE_DIR/explore_failure_class.txt"
  exit 2
fi

date +%s > "$EVIDENCE_DIR/explore_process_start_time.txt"
start_owned explore_lite ros2 run explore_lite explore --ros-args \
  -p use_sim_time:=true \
  -p robot_base_frame:=base_link \
  -p costmap_topic:=/map \
  -p costmap_updates_topic:=/map_updates \
  -p planner_frequency:=0.2 \
  -p progress_timeout:=60.0 \
  -p visualize:=true \
  -p min_frontier_size:=0.5 >/dev/null

sleep "$GUARD_DURATION"

python3 - "$EVIDENCE_DIR" <<'PY'
import json, sys, pathlib
e=pathlib.Path(sys.argv[1])
d=json.load(open(e/"explore_guard_results.json")) if (e/"explore_guard_results.json").exists() else {}
raw=d.get("raw_goal_count",0); fwd=d.get("forwarded_goal_count",0); calls=d.get("planner_call_count",0)
if raw < 1:
    cls="NO_RAW_GOAL"
elif fwd < 1:
    cls="GUARD_REJECTED_OR_PLANNER_FAILED"
else:
    cls="PASS"
(e/"explore_failure_class.txt").write_text(cls+"\\n")
print(cls)
PY

"$SCRIPT_DIR/p13_collect_results.sh"
trap - EXIT
cleanup
