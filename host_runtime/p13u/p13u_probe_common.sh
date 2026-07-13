#!/usr/bin/env bash

P13U_ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
P13U_PM="$P13U_ROOT/host_runtime/p13c/p13c_process_manager.sh"

# shellcheck disable=SC1091
source "$P13U_ROOT/host_runtime/p13c/p13c_common.sh"
# shellcheck disable=SC1091
source "$P13U_ROOT/host_runtime/p13c/p13c_runtime_gate.sh"
# shellcheck disable=SC1091
source "$P13U_ROOT/host_runtime/p13c/p13c_action_contract.sh"

p13u_initialize_probe() {
  local report_root=$1 prefix=$2
  p13c_safe_source_ros_environment "$P13U_ROOT"
  p13c_validate_action_contract_values
  REPORT_DIR=$(p13c_allocate_report_dir "$report_root" "$prefix")
  export REPORT_DIR
  mkdir -p "$REPORT_DIR"/{config,evidence,logs,pids}
  mkdir -p "$report_root"
  printf '%s\n' "$REPORT_DIR" > "$report_root/LATEST_REPORT_PATH.txt"
  printf 'role\twrapper_pid\tchild_pid\tprocess_start_ticks\tparent_pid\tfull_cmdline\texecutable\treport_dir\tros_domain_id\n' \
    > "$REPORT_DIR/pids/process_manifest.tsv"
  printf 'expected_natural_exit_count=0\nunexpected_early_exit_count=0\n' \
    > "$REPORT_DIR/evidence/runtime_process_metrics.env"
  p13c_stage_timeline_init "$REPORT_DIR"
  p13c_stale_planner_precheck "$REPORT_DIR"
}

p13u_start_planner_stack() {
  local rate=${RATE:-0.5}
  CURRENT_STAGE=START_CMD_VEL_MONITOR
  "$P13U_PM" start cmd_vel_monitor "$REPORT_DIR" python3 "$P13U_ROOT/host_runtime/p13/tools/p13_cmd_vel_monitor.py" \
    --csv "$REPORT_DIR/evidence/cmd_vel_monitor.csv" --json "$REPORT_DIR/evidence/cmd_vel_monitor.json" >/dev/null
  p13c_process_alive_gate "$REPORT_DIR" cmd_vel_monitor /p13_cmd_vel_monitor >/dev/null

  CURRENT_STAGE=START_PLANAR_TF_BRIDGE
  "$P13U_PM" start planar_tf_bridge "$REPORT_DIR" python3 "$P13U_ROOT/host_runtime/p13c/tools/p13c_planar_tf_bridge.py" \
    --ros-args -r __ns:=/p13c -r __node:=ground_tf_bridge -p use_sim_time:=true >/dev/null
  p13c_process_alive_gate "$REPORT_DIR" planar_tf_bridge /p13c/ground_tf_bridge >/dev/null

  CURRENT_STAGE=START_PROJECTOR
  "$P13U_PM" start raytrace_projector "$REPORT_DIR" ros2 run p12_canonical_map_tools p12_ground_raytrace_projector \
    --ros-args -r __ns:=/p13c -r __node:=raytrace_projector -p use_sim_time:=true \
    -p cloud_topic:=/cloud_registered -p odom_topic:=/ground/odom -p map_topic:=/map \
    -p debug_map_topic:=/p12/map -p map_frame:=map -p resolution:=0.20 \
    -p origin_x:=-28.8 -p origin_y:=-28.8 -p width_m:=54.0 -p height_m:=55.6 \
    -p point_stride:=6 -p max_ray_range:=20.0 -p height_mode:=global \
    -p obstacle_z_min:=0.10 -p obstacle_z_max:=1.80 -p minimum_observations:=2 \
    -p metrics_csv:="$REPORT_DIR/evidence/projector_metrics.csv" >/dev/null
  p13c_process_alive_gate "$REPORT_DIR" raytrace_projector /p13c/raytrace_projector >/dev/null

  CURRENT_STAGE=START_BAG_PLAY
  "$P13U_PM" start bag_play "$REPORT_DIR" ros2 bag play "$FAST_LIVO_BAG" --clock --rate "$rate" \
    --topics /aft_mapped_to_init /cloud_registered /tf /tf_static /path >/dev/null
  p13c_process_alive_gate "$REPORT_DIR" bag_play >/dev/null

  CURRENT_STAGE=WAIT_MAP
  python3 "$P13U_ROOT/host_runtime/p13/tools/p13_readiness_gate.py" --timeout 120 --map-topic /map \
    --global-frame map --robot-frame base_footprint --footprint-radius 0.30 \
    --output-json "$REPORT_DIR/evidence/readiness.json"

  cp "$P13U_ROOT/host_runtime/p13u/config/p13u_nav2_params.yaml" "$REPORT_DIR/config/p13u_nav2_params.yaml"
  CURRENT_STAGE=START_NAV2
  "$P13U_PM" start planner_server "$REPORT_DIR" ros2 run nav2_planner planner_server --ros-args \
    -r __ns:=/p13c -r __node:=planner_server "${planner_action_remaps[@]}" "${planner_map_remaps[@]}" \
    --params-file "$REPORT_DIR/config/p13u_nav2_params.yaml" >/dev/null
  CURRENT_STAGE=WAIT_PLANNER_READY
  p13c_planner_readiness_gate "$REPORT_DIR" /p13c/planner_server "$REPORT_DIR/logs/planner_server.log"
}

p13u_capture_costmap_contract() {
  p13c_capture_command_evidence "$REPORT_DIR/evidence/map_topic_info_verbose.txt" ros2 topic info /map -v
  p13c_capture_command_evidence "$REPORT_DIR/evidence/global_costmap_node_info.txt" ros2 node info /p13c/global_costmap/global_costmap
  p13c_capture_command_evidence "$REPORT_DIR/evidence/global_costmap_params.yaml" ros2 param dump /p13c/global_costmap/global_costmap
  {
    timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 param get /p13c/global_costmap/global_costmap static_layer.map_topic
    timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 param get /p13c/global_costmap/global_costmap static_layer.map_subscribe_transient_local
    timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 param get /p13c/global_costmap/global_costmap static_layer.subscribe_to_updates
  } > "$REPORT_DIR/evidence/static_layer_params.yaml" 2>&1
}

p13u_wait_costmap_ready() {
  local timeout_sec=${GLOBAL_COSTMAP_READY_TIMEOUT_SEC:-45} lifecycle_output
  p13u_capture_costmap_contract
  lifecycle_output=$(timeout 5s env ROS2CLI_DISABLE_DAEMON=1 ros2 lifecycle get /p13c/global_costmap/global_costmap 2>&1)
  printf '%s\n' "$lifecycle_output" > "$REPORT_DIR/evidence/global_costmap_lifecycle.txt"
  printf '%s\n' "$lifecycle_output" | grep -Eqi 'active|state id=3'
  timeout --signal=INT --kill-after=5s "$((timeout_sec + 10))s" python3 \
    "$P13U_ROOT/host_runtime/p13u/p13u_costmap_readiness.py" --timeout "$timeout_sec" \
    --output-dir "$REPORT_DIR/evidence" > "$REPORT_DIR/logs/costmap_readiness.log" 2>&1
}

p13u_stop_stack() {
  "$P13U_PM" stop "$REPORT_DIR"
}

p13u_nonzero_cmd_vel_count() {
  python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("nonzero_cmd_vel_total_count", -1))' \
    "$REPORT_DIR/evidence/cmd_vel_monitor.json"
}
