#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
STATE_DIR=${P13C_STATE_DIR:-$ROOT/host_runtime/p13c/state}
RUNTIME_ENV=${RUNTIME_ENV:-$STATE_DIR/runtime.env}
FORCE_NEW_DOMAIN=${FORCE_NEW_DOMAIN:-0}
mkdir -p "$STATE_DIR"
used_file="$STATE_DIR/used_domains.txt"
selection_file="$STATE_DIR/domain_selection.env"
: > "$used_file"

# shellcheck disable=SC1091
source "$ROOT/host_runtime/p13c/p13c_common.sh"

runtime_value() {
  local key=$1
  awk -F= -v key="$key" '$1 == key {sub(/^[^=]*=/, ""); print; exit}' "$RUNTIME_ENV"
}

runtime_file_is_valid() {
  local key value
  [ -f "$RUNTIME_ENV" ] || return 1
  if grep -Ev '^[A-Z][A-Z0-9_]*=[^[:cntrl:]]*$|^[[:space:]]*$' "$RUNTIME_ENV" | grep -q .; then
    return 1
  fi
  for key in ROOT ROS_DOMAIN_ID ROS_LOCALHOST_ONLY RMW_IMPLEMENTATION FASTDDS_BUILTIN_TRANSPORTS FASTRTPS_DEFAULT_PROFILES_FILE FAST_LIVO_BAG SOURCE_BAG FAST_LIVO_WS MERGE_WS EXPLORE_WS; do
    value=$(runtime_value "$key")
    [ -n "$value" ] || return 1
  done
}

write_selection() {
  local result=$1 selected=$2
  {
    printf 'previous_ros_domain_id=%s\n' "$previous_domain"
    printf 'selected_ros_domain_id=%s\n' "$selected"
    printf 'domain_selection_result=%s\n' "$result"
    printf 'DOMAIN_SELECTION_RESULT=%s\n' "$result"
    printf 'force_new_domain_requested=%s\n' "$FORCE_NEW_DOMAIN"
    printf 'existing_domain_probe_rc=%s\n' "$existing_probe_rc"
    printf 'existing_domain_critical_node_count=%s\n' "$existing_critical_count"
    printf 'existing_domain_duplicate_name_count=%s\n' "$existing_duplicate_count"
  } > "$selection_file"
}

runtime_valid=0
previous_domain=
existing_probe_rc=NOT_ATTEMPTED
existing_critical_count=NOT_ATTEMPTED
existing_duplicate_count=NOT_ATTEMPTED
if runtime_file_is_valid; then
  previous_domain=$(runtime_value ROS_DOMAIN_ID)
  if [[ "$previous_domain" =~ ^[0-9]+$ ]] && [ "$previous_domain" -ge 190 ] && [ "$previous_domain" -le 220 ]; then
    runtime_valid=1
  fi
fi

if [ "$FORCE_NEW_DOMAIN" != "1" ] && [ "$runtime_valid" -eq 1 ]; then
  probe_stderr="$STATE_DIR/existing_domain_node_list.stderr"
  if existing_nodes=$(timeout 5s env ROS_DOMAIN_ID="$previous_domain" ROS_LOCALHOST_ONLY=1 ROS2CLI_DISABLE_DAEMON=1 ros2 node list 2>"$probe_stderr"); then
    existing_probe_rc=0
    existing_critical_count=$(printf '%s\n' "$existing_nodes" | p13c_count_critical_nodes_from_text)
    existing_duplicate_count=$(printf '%s\n' "$existing_nodes" | p13c_count_duplicate_critical_names_from_text)
    printf '%s' "$existing_nodes" > "$STATE_DIR/existing_domain_node_list.txt"
    if [ "$existing_critical_count" -eq 0 ]; then
      write_selection REUSED_EXISTING_DOMAIN "$previous_domain"
      cat "$RUNTIME_ENV"
      exit 0
    fi
  else
    existing_probe_rc=$?
    existing_critical_count=UNKNOWN
    existing_duplicate_count=UNKNOWN
  fi
fi

if [ "$runtime_valid" -eq 1 ]; then
  printf '%s\n' "$previous_domain" >> "$used_file"
fi
for env_file in /proc/[0-9]*/environ; do
  [ -r "$env_file" ] || continue
  process_dir=${env_file%/environ}
  if process_cmd=$(tr '\0' ' ' < "$process_dir/cmdline" 2>/dev/null); then
    :
  else
    continue
  fi
  if [[ "$process_cmd" =~ ros2|python|fast_livo|planner|explore|raytrace|tf_bridge|rviz|rqt ]]; then
    if process_domain=$(tr '\0' '\n' < "$env_file" 2>/dev/null | awk -F= '$1=="ROS_DOMAIN_ID"{print $2; exit}'); then
      if [[ "$process_domain" =~ ^[0-9]+$ ]]; then
        printf '%s\n' "$process_domain" >> "$used_file"
      fi
    fi
  fi
done

selected=
for id in $(seq 190 220); do
  if grep -qx "$id" "$used_file"; then
    continue
  fi
  selected=$id
  break
done
if [ -z "$selected" ]; then
  echo "NO_FREE_DOMAIN_IN_190_220" >&2
  exit 2
fi

cat > "$RUNTIME_ENV" <<EOF
ROOT=$ROOT
ROS_DOMAIN_ID=$selected
ROS_LOCALHOST_ONLY=1
RMW_IMPLEMENTATION=rmw_fastrtps_cpp
FASTDDS_BUILTIN_TRANSPORTS=UDPv4
FASTRTPS_DEFAULT_PROFILES_FILE=$ROOT/config/p13_fastdds_udp_only.xml
FAST_LIVO_BAG=$ROOT/derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013
SOURCE_BAG=$ROOT/rosbag2_2026_06_26-11_03_11
FAST_LIVO_WS=$ROOT/fast_livo_reprocess_ws
MERGE_WS=$ROOT/merge_mapping_ws
EXPLORE_WS=$ROOT/p10_explore_ws
EOF

write_selection SELECTED_NEW_DOMAIN "$selected"
cat "$RUNTIME_ENV"
