#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
BAG=${BAG:-$ROOT/derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013}
REPORT_DIR=${REPORT_DIR:-$ROOT/reports/p12_canonical_map_recovery/v6_p12_20260711_142810}
RATE=${RATE:-1.0}
RUN_LABEL=${RUN_LABEL:-rate_1p0}
WALL_TIMEOUT_SEC=${WALL_TIMEOUT_SEC:-150}
DOMAIN_ID=${DOMAIN_ID:-112}

LOG_DIR="$REPORT_DIR/logs"
EVIDENCE_DIR="$REPORT_DIR/evidence"
mkdir -p "$LOG_DIR" "$EVIDENCE_DIR"

export ROS_DOMAIN_ID="$DOMAIN_ID"
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="$LOG_DIR/ros_${RUN_LABEL}"
mkdir -p "$ROS_LOG_DIR"

set +u
source /opt/ros/humble/setup.bash
source "$ROOT/merge_mapping_ws/install/setup.bash"
set -u

pids=()
cleanup() {
  local pid
  for pid in "${pids[@]:-}"; do
    if kill -0 "$pid" 2>/dev/null; then
      kill -INT "$pid" 2>/dev/null || true
    fi
  done
  for pid in "${pids[@]:-}"; do
    wait "$pid" 2>/dev/null || true
  done
}
trap cleanup EXIT

ros2 run ground_mapping_bridge ground_tf_bridge_node --ros-args \
  -p use_sim_time:=true \
  -p native_odom_topic:=/aft_mapped_to_init \
  -p publish_ground_odom_topic:=/ground/odom \
  -p publish_compat_odom_topic:=/odom \
  -p compat_map_frame:=map \
  -p compat_odom_frame:=odom \
  -p compat_base_frame:=base_link \
  > "$LOG_DIR/${RUN_LABEL}_ground_tf_bridge.log" 2>&1 &
pids+=("$!")

ros2 run p12_canonical_map_tools p12_registered_cloud_accumulator --ros-args \
  -p use_sim_time:=true \
  -p input_topic:=/cloud_registered \
  -p output_topic:=/validation/fast_livo/laser_map \
  -p contract_topic:=/Laser_map \
  -p publish_rate:=1.0 \
  -p metrics_csv:="$EVIDENCE_DIR/${RUN_LABEL}_accumulator_metrics.csv" \
  -p final_pcd:="$EVIDENCE_DIR/${RUN_LABEL}_final_accumulated_map.pcd" \
  > "$LOG_DIR/${RUN_LABEL}_accumulator.log" 2>&1 &
pids+=("$!")

ros2 run p12_canonical_map_tools p12_ground_raytrace_projector --ros-args \
  -p use_sim_time:=true \
  -p cloud_topic:=/cloud_registered \
  -p odom_topic:=/ground/odom \
  -p map_topic:=/map \
  -p debug_map_topic:=/p12/map \
  -p map_frame:=map \
  -p resolution:=0.20 \
  -p origin_x:=-35.0 \
  -p origin_y:=-35.0 \
  -p width_m:=70.0 \
  -p height_m:=70.0 \
  -p point_stride:=4 \
  -p max_ray_range:=20.0 \
  -p height_mode:=global \
  -p obstacle_z_min:=0.10 \
  -p obstacle_z_max:=1.80 \
  -p minimum_observations:=2 \
  -p metrics_csv:="$EVIDENCE_DIR/${RUN_LABEL}_projector_metrics.csv" \
  > "$LOG_DIR/${RUN_LABEL}_projector.log" 2>&1 &
pids+=("$!")

ros2 run p12_canonical_map_tools p12_online_map_probe --ros-args \
  -p use_sim_time:=true \
  -p map_topic:=/map \
  -p odom_topic:=/ground/odom \
  -p footprint_radius:=0.30 \
  -p metrics_json:="$EVIDENCE_DIR/${RUN_LABEL}_map_probe_metrics.json" \
  -p pairs_csv:="$EVIDENCE_DIR/${RUN_LABEL}_map_odom_pairs.csv" \
  > "$LOG_DIR/${RUN_LABEL}_map_probe.log" 2>&1 &
pids+=("$!")

for i in $(seq 1 80); do
  if ros2 --no-daemon node list 2>/dev/null | grep -q '/p12_ground_raytrace_projector' && \
     ros2 --no-daemon node list 2>/dev/null | grep -q '/p12_registered_cloud_accumulator' && \
     ros2 --no-daemon node list 2>/dev/null | grep -q '/ground_tf_bridge_node'; then
    break
  fi
  sleep 0.25
done

{
  echo "node,use_sim_time"
  for node in /p12_registered_cloud_accumulator /p12_ground_raytrace_projector /p12_online_map_probe /ground_tf_bridge_node; do
    value=$(ros2 --no-daemon param get "$node" use_sim_time 2>&1 || true)
    printf '%s,"%s"\n' "$node" "$value"
  done
} > "$EVIDENCE_DIR/${RUN_LABEL}_node_use_sim_time.csv"

timeout --preserve-status "$WALL_TIMEOUT_SEC" \
  ros2 bag play "$BAG" --clock 40 --rate "$RATE" \
    --topics /aft_mapped_to_init /cloud_registered \
  > "$LOG_DIR/${RUN_LABEL}_bag_play.log" 2>&1 || true

sleep 3

ros2 --no-daemon topic info /map --verbose > "$EVIDENCE_DIR/${RUN_LABEL}_map_topic_qos.txt" 2>&1 || true

cleanup
trap - EXIT

python3 - "$EVIDENCE_DIR" "$RUN_LABEL" <<'PY'
import csv, json, math, sys
from pathlib import Path
e=Path(sys.argv[1]); label=sys.argv[2]
def rows(path):
    if not path.exists(): return []
    with open(path, newline='') as f: return list(csv.DictReader(f))
acc=rows(e/f"{label}_accumulator_metrics.csv")
proj=rows(e/f"{label}_projector_metrics.csv")
pairs=rows(e/f"{label}_map_odom_pairs.csv")
summary={
  "label": label,
  "accumulator_input_count": len(acc),
  "accumulator_publish_count": int(acc[-1]["publish_count"]) if acc else 0,
  "accumulator_input_header_start": float(acc[0]["input_stamp_sec"]) if acc else None,
  "accumulator_input_header_end": float(acc[-1]["input_stamp_sec"]) if acc else None,
  "projector_cloud_count": len(proj),
  "projector_publish_count": int(proj[-1]["map_publish_count"]) if proj else 0,
  "map_pair_count": len(pairs),
  "map_odom_max_time_error_sec": max((abs(float(r["map_minus_odom_sec"])) for r in pairs), default=None),
}
if summary["accumulator_input_header_start"] is not None:
    summary["accumulator_input_header_duration_sec"]=summary["accumulator_input_header_end"]-summary["accumulator_input_header_start"]
with open(e/f"{label}_time_contract_summary.json","w") as f:
    json.dump(summary,f,indent=2,sort_keys=True)
print(json.dumps(summary,indent=2,sort_keys=True))
PY
