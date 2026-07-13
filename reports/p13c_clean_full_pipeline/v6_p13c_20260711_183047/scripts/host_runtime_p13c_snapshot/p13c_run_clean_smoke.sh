#!/usr/bin/env bash
set -euo pipefail
ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
"$ROOT/host_runtime/p13c/p13c_select_isolated_domain.sh" >/dev/null
source "$ROOT/host_runtime/p13c/p13c_env.sh"

TS=$(date +%Y%m%d_%H%M%S)
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13c_clean_full_pipeline}
REPORT_DIR=${REPORT_DIR:-$REPORT_ROOT/v6_p13c_smoke_$TS}
mkdir -p "$REPORT_DIR"/{logs,evidence,config,pids}
printf '%s\n' "$REPORT_DIR" > "$REPORT_ROOT/LATEST_REPORT_PATH.txt"
PM="$ROOT/host_runtime/p13c/p13c_process_manager.sh"
RATE=${RATE:-0.5}

cleanup(){ "$PM" stop "$REPORT_DIR" || true; }
trap cleanup EXIT INT TERM

ros2 daemon stop >/dev/null 2>&1 || true
ros2 daemon start >/dev/null 2>&1 || true
dup=$(ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>/dev/null | grep -E '/p13c/(ground_tf_bridge|raytrace_projector|planner_server|explore_goal_guard|explore_lite|cmd_vel_monitor|runtime_monitor)' | wc -l)
echo "duplicate_critical_node_count=$dup" > "$REPORT_DIR/evidence/duplicate_graph.env"
if [ "$dup" -ne 0 ]; then echo "DUPLICATE_GRAPH"; exit 2; fi

"$PM" start cmd_vel_monitor "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_cmd_vel_monitor.py" --csv "$REPORT_DIR/evidence/cmd_vel_monitor.csv" --json "$REPORT_DIR/evidence/cmd_vel_monitor.json" >/dev/null
"$PM" start planar_tf_bridge "$REPORT_DIR" python3 "$ROOT/host_runtime/p13c/tools/p13c_planar_tf_bridge.py" --ros-args -r __ns:=/p13c -r __node:=ground_tf_bridge -p use_sim_time:=true >/dev/null
"$PM" start raytrace_projector "$REPORT_DIR" ros2 run p12_canonical_map_tools p12_ground_raytrace_projector --ros-args -r __ns:=/p13c -r __node:=raytrace_projector -p use_sim_time:=true -p cloud_topic:=/cloud_registered -p odom_topic:=/ground/odom -p map_topic:=/map -p debug_map_topic:=/p12/map -p map_frame:=map -p resolution:=0.20 -p origin_x:=-28.8 -p origin_y:=-28.8 -p width_m:=54.0 -p height_m:=55.6 -p point_stride:=6 -p max_ray_range:=20.0 -p height_mode:=global -p obstacle_z_min:=0.10 -p obstacle_z_max:=1.80 -p minimum_observations:=2 -p metrics_csv:="$REPORT_DIR/evidence/projector_metrics.csv" >/dev/null
"$PM" start bag_record "$REPORT_DIR" ros2 bag record -o "$ROOT/derived_rosbags/rosbag2_v6_p13c_smoke_evidence_$TS" /map /p12/map /p12/projection_status /ground/odom /tf /tf_static /p13c/explore/raw_goal /p13c/explore/relocated_goal /p13c/explore/forwarded_goal /p13c/explore/rejected_goal /p13c/explore/path /p13c/planner_paths >/dev/null
"$PM" start bag_play "$REPORT_DIR" ros2 bag play "$FAST_LIVO_BAG" --clock --rate "$RATE" --topics /aft_mapped_to_init /cloud_registered /tf /tf_static /path >/dev/null

python3 "$ROOT/host_runtime/p13/tools/p13_readiness_gate.py" --timeout 240 --map-topic /map --global-frame map --robot-frame base_footprint --footprint-radius 0.30 --output-json "$REPORT_DIR/evidence/readiness.json"

cp "$ROOT/reports/p12_canonical_map_recovery/v6_p12_20260711_142810/validation_config/p12_nav2_safe_planner_params.yaml" "$REPORT_DIR/config/p13c_nav2_params.yaml"
"$PM" start planner_server "$REPORT_DIR" ros2 run nav2_planner planner_server --ros-args -r __ns:=/p13c -r __node:=planner_server -r /p13c/compute_path_to_pose:=/compute_path_to_pose --params-file "$REPORT_DIR/config/p13c_nav2_params.yaml" >/dev/null
timeout 30 ros2 lifecycle set /p13c/planner_server configure > "$REPORT_DIR/logs/planner_configure.log" 2>&1 || true
timeout 30 ros2 lifecycle set /p13c/planner_server activate > "$REPORT_DIR/logs/planner_activate.log" 2>&1 || true

for i in $(seq 1 120); do
  c=$(ROS2CLI_DISABLE_DAEMON=1 ros2 action info /compute_path_to_pose 2>/dev/null | awk '/Action servers:/ {getline; print}' | grep -c . || true)
  if [ "$c" -eq 1 ]; then echo "$c" > "$REPORT_DIR/evidence/compute_path_to_pose_server_count.txt"; break; fi
  sleep 0.5
done

"$PM" start explore_goal_guard "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_explore_goal_guard.py" --navigate-action /navigate_to_pose --compute-action /compute_path_to_pose --map-topic /map --costmap-topic /p13c/global_costmap/costmap --odom-topic /ground/odom --global-frame map --robot-frame base_footprint --duration 180 --output-dir "$REPORT_DIR/evidence" --ros-args -r __ns:=/p13c -r __node:=explore_goal_guard -p use_sim_time:=true >/dev/null

for i in $(seq 1 120); do
  c=$(ROS2CLI_DISABLE_DAEMON=1 ros2 action info /navigate_to_pose 2>/dev/null | awk '/Action servers:/ {getline; print}' | grep -c . || true)
  if [ "$c" -eq 1 ]; then echo "$c" > "$REPORT_DIR/evidence/navigate_to_pose_server_count.txt"; break; fi
  sleep 0.5
done

"$PM" start explore_lite "$REPORT_DIR" ros2 run explore_lite explore --ros-args -r __ns:=/p13c -r __node:=explore_lite -r /p13c/navigate_to_pose:=/navigate_to_pose -p use_sim_time:=true -p costmap_topic:=/map -p costmap_updates_topic:=/map_updates -p robot_base_frame:=base_footprint -p global_frame:=map -p planner_frequency:=0.2 -p progress_timeout:=60.0 -p visualize:=true -p min_frontier_size:=0.5 >/dev/null

sleep 260

python3 "$ROOT/host_runtime/p13c/tools/p13c_summarize.py" --report-dir "$REPORT_DIR" --mode smoke
trap - EXIT
cleanup
