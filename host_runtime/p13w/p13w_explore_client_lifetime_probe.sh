#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
REPORT_ROOT=${REPORT_ROOT:-$ROOT/reports/p13w_client_lifetime_probes}
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13u/p13u_probe_common.sh"
# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13q/p13q_supervisor.sh"

cleanup_done=0
cleanup() {
  local original_rc=$? cleanup_rc=0
  trap - EXIT INT TERM
  if [ "$cleanup_done" != 1 ] && [ -n "${REPORT_DIR:-}" ]; then p13u_stop_stack || cleanup_rc=$?; fi
  [ -n "${REPORT_DIR:-}" ] && printf 'probe_exit_code=%s\ncleanup_exit_code=%s\n' "$original_rc" "$cleanup_rc" \
    > "$REPORT_DIR/evidence/probe_exit_status.env"
  exit "$original_rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

p13u_initialize_probe "$REPORT_ROOT" p13w_client_lifetime_probe
p13u_start_planner_stack
p13u_wait_costmap_ready

CURRENT_STAGE=START_GUARD
"$P13U_PM" start explore_goal_guard "$REPORT_DIR" python3 "$ROOT/host_runtime/p13/tools/p13_explore_goal_guard.py" \
  --navigate-action "$P13C_NAVIGATE_ACTION" --compute-action "$P13C_COMPUTE_ACTION" \
  --map-topic /map --costmap-topic /p13c/global_costmap/costmap --odom-topic /ground/odom \
  --global-frame map --robot-frame base_footprint --duration 60 --output-dir "$REPORT_DIR/evidence" \
  --ros-args -r __ns:=/p13c -r __node:=explore_goal_guard -p use_sim_time:=true >/dev/null
p13c_process_alive_gate "$REPORT_DIR" explore_goal_guard /p13c/explore_goal_guard >/dev/null
CURRENT_STAGE=WAIT_NAVIGATE_ACTION
p13c_action_fqn_contract_gate "$REPORT_DIR" navigate "$P13C_NAVIGATE_ACTION" \
  "$P13C_NAMESPACED_NAVIGATE_ACTION" /p13c/explore_goal_guard "$REPORT_DIR/logs/explore_goal_guard.log"

CURRENT_STAGE=START_EXPLORE
explore_args=(--ros-args -r __ns:=/p13c -r __node:=explore_lite "${explore_action_remaps[@]}"
  -p use_sim_time:=true -p navigate_action_name:="$P13C_NAVIGATE_ACTION" -p costmap_topic:=/map
  -p costmap_updates_topic:=/map_updates -p robot_base_frame:=base_footprint -p global_frame:=map
  -p planner_frequency:=0.2 -p progress_timeout:=60.0 -p visualize:=true -p min_frontier_size:=0.5
  --log-level debug)
"$P13U_PM" start explore_lite "$REPORT_DIR" ros2 run explore_lite explore "${explore_args[@]}" >/dev/null
p13c_process_alive_gate "$REPORT_DIR" explore_lite /p13c/explore_lite >/dev/null

CURRENT_STAGE=WAIT_EXPLORE_CLIENT_STABLE
EXPLORE_ACTION_CONTRACT_TIMEOUT_SEC=${EXPLORE_ACTION_CONTRACT_TIMEOUT_SEC:-20}
EXPLORE_ACTION_CONTRACT_POLL_SEC=${EXPLORE_ACTION_CONTRACT_POLL_SEC:-1}
EXPLORE_ACTION_STABLE_SEC=${EXPLORE_ACTION_STABLE_SEC:-3}
if p13q_explore_action_contract_gate "$REPORT_DIR"; then
  :
else
  rc=$?
  printf 'P13W_EXPLORE_CLIENT_LIFETIME_PROBE=FAIL\nfailure_class=%s\n' \
    "${P13Q_FAILURE_CLASS:-EXPLORE_ACTION_GRAPH_DISCOVERY_TIMEOUT}" >&2
  exit "$rc"
fi

sleep 7
final_info=$(timeout 3s env ROS2CLI_DISABLE_DAEMON=1 ros2 action info /navigate_to_pose 2>&1)
printf '%s\n' "$final_info" > "$REPORT_DIR/evidence/navigate_action_info_after_10s.txt"
final_clients=$(printf '%s\n' "$final_info" | p13c_parse_action_client_count_from_text)
final_servers=$(printf '%s\n' "$final_info" | p13c_parse_action_server_count_from_text)
explore_pid=$(p13q_manifest_pid "$REPORT_DIR" explore_lite)
python3 "$ROOT/host_runtime/p13w/p13w_client_log_audit.py" --log "$REPORT_DIR/logs/explore_lite.log" \
  --output-json "$REPORT_DIR/evidence/explore_client_log_lifetime.json" \
  > "$REPORT_DIR/logs/explore_client_log_audit.log" 2>&1
if ! kill -0 "$explore_pid" 2>/dev/null || \
   ! timeout 3s env ROS2CLI_DISABLE_DAEMON=1 ros2 node list | grep -Fxq /p13c/explore_lite || \
   [ "$final_clients" -lt 1 ] || [ "$final_servers" -ne 1 ] || \
   grep -q 'Action client finalized' "$REPORT_DIR/logs/explore_lite.log"; then
  printf 'P13W_EXPLORE_CLIENT_LIFETIME_PROBE=FAIL\nfailure_class=EXPLORE_ACTION_CLIENT_LIFETIME_LOST\n' >&2
  exit 68
fi
{
  printf 'configured_action=/navigate_to_pose\n'
  printf 'guard_server_count=1\n'
  printf 'explore_client_count_after_3s=1\n'
  printf 'explore_client_count_after_10s=%s\n' "$final_clients"
  printf 'explore_leaf_alive=True\nexplore_node_alive=True\n'
  printf 'client_finalized_before_cleanup=False\n'
} > "$REPORT_DIR/evidence/client_lifetime_result.env"

p13u_stop_stack
cleanup_done=1
nonzero_count=$(p13u_nonzero_cmd_vel_count)
[ "$nonzero_count" -eq 0 ] || exit 51
printf 'probe_result=PASS\nnonzero_cmd_vel_count=0\n' > "$REPORT_DIR/evidence/probe_result.env"
printf 'P13W_EXPLORE_CLIENT_LIFETIME_PROBE=PASS\nprobe_report=%s\n' "$REPORT_DIR"
