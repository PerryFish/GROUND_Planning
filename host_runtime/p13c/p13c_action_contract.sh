#!/usr/bin/env bash

export P13C_COMPUTE_ACTION="${P13C_COMPUTE_ACTION:-/p13c/compute_path_to_pose}"
export P13C_NAVIGATE_ACTION="${P13C_NAVIGATE_ACTION:-/navigate_to_pose}"
export P13C_GLOBAL_COMPUTE_ACTION=/compute_path_to_pose
export P13C_NAMESPACED_NAVIGATE_ACTION=/p13c/navigate_to_pose

# Nav2 provides the compute action natively under the node namespace.
planner_action_remaps=()
planner_map_remaps=()
explore_action_remaps=(-r navigate_to_pose:="$P13C_NAVIGATE_ACTION")

p13c_validate_action_contract_values() {
  case "$P13C_COMPUTE_ACTION" in
    /*) ;;
    *) printf 'P13C_COMPUTE_ACTION_MUST_BE_ABSOLUTE value=%s\n' "$P13C_COMPUTE_ACTION" >&2; return 60 ;;
  esac
  case "$P13C_NAVIGATE_ACTION" in
    /*) ;;
    *) printf 'P13C_NAVIGATE_ACTION_MUST_BE_ABSOLUTE value=%s\n' "$P13C_NAVIGATE_ACTION" >&2; return 60 ;;
  esac
  if [ "$P13C_COMPUTE_ACTION" != /p13c/compute_path_to_pose ]; then
    printf 'P13C_COMPUTE_ACTION_CONTRACT_INVALID expected=/p13c/compute_path_to_pose actual=%s\n' "$P13C_COMPUTE_ACTION" >&2
    return 61
  fi
  if [ "$P13C_NAVIGATE_ACTION" != /navigate_to_pose ]; then
    printf 'P13C_NAVIGATE_ACTION_CONTRACT_INVALID expected=/navigate_to_pose actual=%s\n' "$P13C_NAVIGATE_ACTION" >&2
    return 61
  fi
}

p13c_action_server_node_from_evidence() {
  local evidence_file=$1
  awk '/^[[:space:]]+\// {print $1; exit}' "$evidence_file"
}

p13c_capture_action_contract_context() {
  local report_dir=$1 prefix=$2 expected_node=$3 evidence
  evidence="$report_dir/evidence"
  if [ "$prefix" = planner ]; then
    p13c_capture_command_evidence "$evidence/action_list_after_planner.txt" ros2 action list -t
    p13c_capture_command_evidence "$evidence/planner_node_info.txt" ros2 node info "$expected_node"
  else
    p13c_capture_command_evidence "$evidence/action_list_after_guard.txt" ros2 action list -t
    p13c_capture_command_evidence "$evidence/guard_node_info.txt" ros2 node info "$expected_node"
  fi
}

p13c_compute_action_contract_gate() {
  local report_dir=$1 expected_node=$2 log_path=$3
  local attempts=${P13C_ACTION_READY_ATTEMPTS:-120} expected_count global_count server_node contract_result
  local evidence="$report_dir/evidence" contract_file
  contract_file="$evidence/planner_action_contract.env"

  for _ in $(seq 1 "$attempts"); do
    if expected_count=$(p13c_action_server_count "$P13C_COMPUTE_ACTION" "$evidence" namespaced_compute); then :; else return $?; fi
    if global_count=$(p13c_action_server_count "$P13C_GLOBAL_COMPUTE_ACTION" "$evidence" global_compute); then :; else return $?; fi
    server_node=$(p13c_action_server_node_from_evidence "$evidence/namespaced_compute_action_info.txt")
    contract_result=WAITING
    if [ "$expected_count" -gt 0 ] && [ "$global_count" -gt 0 ]; then
      contract_result=DUPLICATE_COMPUTE_ACTION_CONTRACT
    elif [ "$expected_count" -gt 1 ]; then
      contract_result=PLANNER_NAMESPACED_ACTION_DUPLICATE
    elif [ "$expected_count" -eq 1 ] && [ "$server_node" != "$expected_node" ]; then
      contract_result=WRONG_SERVER_NODE
    elif [ "$expected_count" -eq 1 ] && [ "$global_count" -eq 0 ] && [ "$server_node" = "$expected_node" ]; then
      contract_result=PASS
    fi
    {
      printf 'expected_compute_action=%s\n' "$P13C_COMPUTE_ACTION"
      printf 'expected_server_count=1\n'
      printf 'observed_server_count=%s\n' "$expected_count"
      printf 'observed_server_node=%s\n' "$server_node"
      printf 'global_compute_action_alternative=%s\n' "$P13C_GLOBAL_COMPUTE_ACTION"
      printf 'global_alternative_server_count=%s\n' "$global_count"
      printf 'contract_result=%s\n' "$contract_result"
    } > "$contract_file"
    case "$contract_result" in
      PASS)
        p13c_capture_action_contract_context "$report_dir" planner "$expected_node"
        printf '%s\n' "$expected_count" > "$evidence/compute_path_to_pose_server_count.txt"
        printf '%s\n' "$expected_count" > "$evidence/namespaced_compute_action_server_count.txt"
        return 0
        ;;
      DUPLICATE_COMPUTE_ACTION_CONTRACT)
        p13c_capture_action_contract_context "$report_dir" planner "$expected_node"
        p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "" "canonical=$expected_count global=$global_count duplicate contract" "$log_path"
        return 54
        ;;
      PLANNER_NAMESPACED_ACTION_DUPLICATE)
        p13c_capture_action_contract_context "$report_dir" planner "$expected_node"
        p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "" "canonical=$expected_count duplicate servers" "$log_path"
        return 55
        ;;
      WRONG_SERVER_NODE)
        p13c_capture_action_contract_context "$report_dir" planner "$expected_node"
        p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "" "server_node=$server_node expected=$expected_node" "$log_path"
        return 56
        ;;
    esac
    sleep 0.5
  done
  p13c_capture_action_contract_context "$report_dir" planner "$expected_node"
  p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "" "canonical=${expected_count:-UNKNOWN} global=${global_count:-UNKNOWN}" "$log_path"
  return 48
}

# NavigateToPose intentionally remains a global action with a namespaced alternative rejected.
p13c_action_fqn_contract_gate() {
  local report_dir=$1 prefix=$2 expected_action=$3 namespaced_action=$4 expected_node=$5 log_path=$6
  local attempts=${P13C_ACTION_READY_ATTEMPTS:-120} global_count namespaced_count server_node contract_result
  local evidence="$report_dir/evidence" contract_file
  contract_file="$evidence/${prefix}_action_contract.env"
  local global_label="global_${prefix}" namespaced_label="namespaced_${prefix}"

  for _ in $(seq 1 "$attempts"); do
    if global_count=$(p13c_action_server_count "$expected_action" "$evidence" "$global_label"); then :; else return $?; fi
    if namespaced_count=$(p13c_action_server_count "$namespaced_action" "$evidence" "$namespaced_label"); then :; else return $?; fi
    server_node=$(p13c_action_server_node_from_evidence "$evidence/${global_label}_action_info.txt")
    contract_result=WAITING
    if [ "$global_count" -eq 1 ] && [ "$namespaced_count" -eq 0 ] && [ "$server_node" = "$expected_node" ]; then
      contract_result=PASS
    elif [ "$global_count" -eq 0 ] && [ "$namespaced_count" -gt 0 ]; then
      contract_result=FQN_MISMATCH
    fi
    {
      printf 'expected_action=%s\n' "$expected_action"
      printf 'observed_global_server_count=%s\n' "$global_count"
      printf 'observed_namespaced_server_count=%s\n' "$namespaced_count"
      printf 'server_node=%s\nexpected_server_node=%s\ncontract_result=%s\n' "$server_node" "$expected_node" "$contract_result"
    } > "$contract_file"
    if [ "$contract_result" = PASS ]; then
      p13c_capture_action_contract_context "$report_dir" "$prefix" "$expected_node"
      printf '%s\n' "$global_count" > "$evidence/${expected_action#/}_server_count.txt"
      return 0
    fi
    if [ "$contract_result" = FQN_MISMATCH ]; then
      p13c_capture_action_contract_context "$report_dir" "$prefix" "$expected_node"
      p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "" "global=$global_count namespaced=$namespaced_count" "$log_path"
      return 49
    fi
    sleep 0.5
  done
  p13c_capture_action_contract_context "$report_dir" "$prefix" "$expected_node"
  p13c_stage_event "$report_dir" "$CURRENT_STAGE" FAIL "" "global=${global_count:-UNKNOWN} namespaced=${namespaced_count:-UNKNOWN}" "$log_path"
  return 48
}
