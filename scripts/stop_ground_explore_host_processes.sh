#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
if [ -n "${GROUND_EXPLORE_RUN_DIR:-}" ]; then
  mkdir -p "${GROUND_EXPLORE_RUN_DIR}"
  rm -f "${LATEST}"
  ln -s "${GROUND_EXPLORE_RUN_DIR}" "${LATEST}"
elif [ ! -e "${LATEST}" ]; then
  RUN_DIR="${ROOT}/test-log/$(date +%Y%m%d_%H%M%S)_stop_ground_explore"
  mkdir -p "${RUN_DIR}"
  ln -s "${RUN_DIR}" "${LATEST}"
fi
mkdir -p "${LATEST}"
SUMMARY="${LATEST}/stop_ground_explore_host_processes_summary.md"
LOG="${LATEST}/stop_ground_explore_host_processes.log"
: >"${LOG}"

list_pids() {
  local mode="$1"
  local pattern="$2"
  if [ "${mode}" = "exact" ]; then
    pgrep -x "${pattern}" 2>/dev/null | tr '\n' ' '
  else
    pgrep -f "${pattern}" 2>/dev/null | tr '\n' ' '
  fi
}

filter_own_pids() {
  local pid
  for pid in "$@"; do
    [ -n "${pid}" ] || continue
    [ "${pid}" != "$$" ] || continue
    [ "${pid}" != "${PPID}" ] || continue
    printf '%s ' "${pid}"
  done
}

term_then_kill() {
  local label="$1"
  shift
  local pids=""
  local item mode pattern found
  for item in "$@"; do
    mode="${item%%:*}"
    pattern="${item#*:}"
    found="$(list_pids "${mode}" "${pattern}")"
    # shellcheck disable=SC2086
    pids="${pids} $(filter_own_pids ${found})"
  done
  # shellcheck disable=SC2086
  pids="$(printf '%s\n' ${pids} 2>/dev/null | awk '!seen[$0]++' | tr '\n' ' ')"
  echo "${label}_initial_pids=${pids:-NONE}" >>"${LOG}"
  if [ -n "${pids}" ]; then
    # shellcheck disable=SC2086
    kill -TERM ${pids} >>"${LOG}" 2>&1 || true
  fi
}

still_alive() {
  local item mode pattern found all=""
  for item in "$@"; do
    mode="${item%%:*}"
    pattern="${item#*:}"
    found="$(list_pids "${mode}" "${pattern}")"
    # shellcheck disable=SC2086
    all="${all} $(filter_own_pids ${found})"
  done
  # shellcheck disable=SC2086
  printf '%s\n' ${all} 2>/dev/null | awk '!seen[$0]++' | tr '\n' ' '
}

term_then_kill tb3_launch "regex:tb3_simulation_launch.py"
term_then_kill spawn_entity "regex:spawn_entity.py"
term_then_kill gzserver "exact:gzserver"
term_then_kill gzclient "exact:gzclient"
term_then_kill rviz2 "exact:rviz2"
term_then_kill explore "regex:explore.launch.py" "regex:explore_lite" "exact:explore"
term_then_kill nav2 "exact:nav2_container" "exact:component_container_isolated"
term_then_kill slam_toolbox "regex:slam_toolbox"

sleep 3

kill_remaining() {
  local label="$1"
  shift
  local remaining
  remaining="$(still_alive "$@")"
  echo "${label}_remaining_after_term=${remaining:-NONE}" >>"${LOG}"
  if [ -n "${remaining}" ]; then
    # shellcheck disable=SC2086
    kill -KILL ${remaining} >>"${LOG}" 2>&1 || true
  fi
}

kill_remaining tb3_launch "regex:tb3_simulation_launch.py"
kill_remaining spawn_entity "regex:spawn_entity.py"
kill_remaining gzserver "exact:gzserver"
kill_remaining gzclient "exact:gzclient"
kill_remaining rviz2 "exact:rviz2"
kill_remaining explore "regex:explore.launch.py" "regex:explore_lite" "exact:explore"
kill_remaining nav2 "exact:nav2_container" "exact:component_container_isolated"
kill_remaining slam_toolbox "regex:slam_toolbox"

sleep 1

stopped_tb3_launch="$( [ -z "$(still_alive "regex:tb3_simulation_launch.py")" ] && echo PASS || echo FAIL )"
stopped_gzserver="$( [ -z "$(still_alive "exact:gzserver")" ] && echo PASS || echo FAIL )"
stopped_gzclient="$( [ -z "$(still_alive "exact:gzclient")" ] && echo PASS || echo FAIL )"
stopped_rviz2="$( [ -z "$(still_alive "exact:rviz2")" ] && echo PASS || echo FAIL )"
stopped_explore="$( [ -z "$(still_alive "regex:explore.launch.py" "regex:explore_lite" "exact:explore")" ] && echo PASS || echo FAIL )"

port_11345_free=PASS
port_11345_owner="NONE"
if ss -ltnp 2>/dev/null | grep -q ':11345'; then
  port_11345_free=FAIL
  port_11345_owner="$(ss -ltnp 2>/dev/null | grep ':11345' | sed -n '1,5p' | tr '\n' ';')"
fi

remaining_gazebo_processes="$(pgrep -af 'gzserver|gzclient|tb3_simulation_launch.py|spawn_entity.py' 2>/dev/null | grep -v "$$" || true)"
[ -n "${remaining_gazebo_processes}" ] || remaining_gazebo_processes="NONE"

stop_ground_explore_host_processes=PASS
if [ "${stopped_tb3_launch}" != "PASS" ] || [ "${stopped_gzserver}" != "PASS" ] || [ "${stopped_gzclient}" != "PASS" ] || [ "${stopped_rviz2}" != "PASS" ] || [ "${stopped_explore}" != "PASS" ] || [ "${port_11345_free}" != "PASS" ]; then
  stop_ground_explore_host_processes=PARTIAL
fi

cat >"${SUMMARY}" <<EOF
# Stop Ground Explore Host Processes Summary

Generated: $(date -Is)

stopped_tb3_launch=${stopped_tb3_launch}
stopped_gzserver=${stopped_gzserver}
stopped_gzclient=${stopped_gzclient}
stopped_rviz2=${stopped_rviz2}
stopped_explore=${stopped_explore}
port_11345_free=${port_11345_free}
port_11345_owner=${port_11345_owner}
remaining_gazebo_processes=${remaining_gazebo_processes}
stop_ground_explore_host_processes=${stop_ground_explore_host_processes}
log=${LOG}
EOF

cat "${SUMMARY}"
