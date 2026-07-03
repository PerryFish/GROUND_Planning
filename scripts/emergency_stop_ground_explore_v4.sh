#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}" "${ROOT}/test-log"
if [ ! -e "${LATEST}" ]; then
  ln -s "${RUN_DIR}" "${LATEST}" 2>/dev/null || true
fi
SUMMARY="${RUN_DIR}/emergency_stop_ground_explore_v4_summary.md"

SELF_PID="$$"
CALLER_PID="${PPID:-0}"
declare -a TARGET_PIDS=()

add_pid() {
  local pid="$1"
  [ -n "${pid}" ] || return 0
  [ "${pid}" = "${SELF_PID}" ] && return 0
  [ "${pid}" = "${CALLER_PID}" ] && return 0
  case " ${TARGET_PIDS[*]:-} " in
    *" ${pid} "*) return 0 ;;
  esac
  TARGET_PIDS+=("${pid}")
}

collect_f_pattern() {
  local pattern="$1" pid cmd
  while read -r pid; do
    [ -n "${pid}" ] || continue
    cmd="$(ps -p "${pid}" -o command= 2>/dev/null || true)"
    [ -n "${cmd}" ] || continue
    case "${cmd}" in
      *codex*|*Code*Codex*) continue ;;
    esac
    add_pid "${pid}"
  done < <(pgrep -f -- "${pattern}" 2>/dev/null || true)
}

collect_x_name() {
  local name="$1" pid
  while read -r pid; do
    add_pid "${pid}"
  done < <(pgrep -x -- "${name}" 2>/dev/null || true)
}

collect_all_targets() {
  TARGET_PIDS=()
  collect_f_pattern "host_run_pose_search_visual_explore_v5.sh"
  collect_f_pattern "search_safe_tb3_spawn_pose_v5.sh"
  collect_f_pattern "host_run_visual_explore_pipeline_v3.sh"
  collect_f_pattern "host_run_official_center_spawn_visual_explore_v4.sh"
  collect_f_pattern "host_run_full_visual_explore_pipeline_v2.sh"
  collect_f_pattern "tb3_simulation_center_spawn_v4.launch.py"
  collect_f_pattern "tb3_simulation_launch.py"
  collect_f_pattern "spawn_entity.py"
  collect_x_name "gzserver"
  collect_x_name "gzclient"
  collect_x_name "rviz2"
  collect_f_pattern "explore.launch.py"
  collect_f_pattern "explore_lite"
  collect_f_pattern "slam_toolbox"
  collect_f_pattern "component_container_isolated"
  collect_f_pattern "nav2_container"
}

stop_pids() {
  local pid
  for pid in "${TARGET_PIDS[@]:-}"; do
    kill -TERM "${pid}" >/dev/null 2>&1 || true
  done
  sleep 3
  for pid in "${TARGET_PIDS[@]:-}"; do
    if kill -0 "${pid}" >/dev/null 2>&1; then
      kill -KILL "${pid}" >/dev/null 2>&1 || true
    fi
  done
}

remaining_pids_for() {
  local mode="$1" pattern="$2" pid out=""
  if [ "${mode}" = "x" ]; then
    while read -r pid; do
      [ -n "${pid}" ] || continue
      out="${out} ${pid}"
    done < <(pgrep -x -- "${pattern}" 2>/dev/null || true)
  else
    while read -r pid; do
      [ -n "${pid}" ] || continue
      [ "${pid}" = "${SELF_PID}" ] && continue
      [ "${pid}" = "${CALLER_PID}" ] && continue
      out="${out} ${pid}"
    done < <(pgrep -f -- "${pattern}" 2>/dev/null || true)
  fi
  [ -z "${out// /}" ] && echo "PASS" || echo "FAIL"
}

port_11345_busy_line() {
  ss -ltnp 2>/dev/null | grep ':11345' || true
}

stop_gazebo_port_owner_if_safe() {
  local line pid cmd
  line="$(port_11345_busy_line)"
  [ -n "${line}" ] || return 0
  while read -r pid; do
    [ -n "${pid}" ] || continue
    cmd="$(ps -p "${pid}" -o command= 2>/dev/null || true)"
    case "${cmd}" in
      *gzserver*|*Gazebo*)
        kill -TERM "${pid}" >/dev/null 2>&1 || true
        sleep 1
        kill -KILL "${pid}" >/dev/null 2>&1 || true
        ;;
    esac
  done < <(printf '%s\n' "${line}" | grep -oE 'pid=[0-9]+' | cut -d= -f2 | sort -u)
}

remaining_processes() {
  local patterns pid cmd rows=""
  patterns='host_run_pose_search_visual_explore_v5.sh|search_safe_tb3_spawn_pose_v5.sh|host_run_visual_explore_pipeline_v3.sh|host_run_official_center_spawn_visual_explore_v4.sh|host_run_full_visual_explore_pipeline_v2.sh|tb3_simulation_center_spawn_v4.launch.py|tb3_simulation_launch.py|spawn_entity.py|gzserver|gzclient|rviz2|explore.launch.py|explore_lite|slam_toolbox|component_container_isolated|nav2_container'
  while read -r pid; do
    [ -n "${pid}" ] || continue
    [ "${pid}" = "${SELF_PID}" ] && continue
    [ "${pid}" = "${CALLER_PID}" ] && continue
    cmd="$(ps -p "${pid}" -o command= 2>/dev/null || true)"
    [ -n "${cmd}" ] || continue
    rows="${rows}${pid}:${cmd}; "
  done < <(pgrep -f -- "${patterns}" 2>/dev/null || true)
  [ -n "${rows}" ] && echo "${rows}" || echo "NONE"
}

collect_all_targets
stop_pids
stop_gazebo_port_owner_if_safe
sleep 1

stopped_pose_search_v5="$(remaining_pids_for f 'host_run_pose_search_visual_explore_v5.sh|search_safe_tb3_spawn_pose_v5.sh')"
stopped_gzserver="$(remaining_pids_for x gzserver)"
stopped_gzclient="$(remaining_pids_for x gzclient)"
stopped_rviz2="$(remaining_pids_for x rviz2)"
stopped_nav2="$(remaining_pids_for f 'nav2_container|component_container_isolated')"
stopped_explore="$(remaining_pids_for f 'explore.launch.py|explore_lite')"
port_line="$(port_11345_busy_line)"
[ -z "${port_line}" ] && port_11345_free=PASS || port_11345_free=FAIL
remaining_ground_explore_processes="$(remaining_processes)"

overall=PASS
for v in "${stopped_pose_search_v5}" "${stopped_gzserver}" "${stopped_gzclient}" "${stopped_rviz2}" "${stopped_nav2}" "${stopped_explore}" "${port_11345_free}"; do
  if [ "${v}" != "PASS" ]; then overall=PARTIAL; fi
done
if [ "${remaining_ground_explore_processes}" != "NONE" ] && [ "${overall}" = "PASS" ]; then overall=PARTIAL; fi

cat >"${SUMMARY}" <<EOF
# Emergency Stop Ground Explore V4 Summary

generated_at=$(date -Is)
stopped_pose_search_v5=${stopped_pose_search_v5}
stopped_gzserver=${stopped_gzserver}
stopped_gzclient=${stopped_gzclient}
stopped_rviz2=${stopped_rviz2}
stopped_nav2=${stopped_nav2}
stopped_explore=${stopped_explore}
port_11345_free=${port_11345_free}
remaining_ground_explore_processes=${remaining_ground_explore_processes}
emergency_stop_ground_explore_v4=${overall}
EOF

cat "${SUMMARY}"
