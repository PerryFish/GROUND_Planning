#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
HOLD_SEC="${V8_14_FINAL_VISUAL_HOLD_SEC:-600}"
while [ "$#" -gt 0 ]; do
  case "$1" in
    --run-dir) RUN_DIR="$2"; shift 2 ;;
    --hold-sec) HOLD_SEC="$2"; shift 2 ;;
    *) shift ;;
  esac
done
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}"
LOG="${RUN_DIR}/final_visual_hold_v8_14.log"
MD="${RUN_DIR}/final_visual_hold_v8_14.md"
RVIZ_PID="$(grep -h '^rviz_pid=' "${RUN_DIR}/rviz_process_v8_14.env" 2>/dev/null | tail -1 | cut -d= -f2- || echo NONE)"
GZCLIENT_PID="$(grep -h '^gzclient_pid=' "${RUN_DIR}/gazebo_process_v8_14.env" 2>/dev/null | tail -1 | cut -d= -f2- || echo NONE)"
echo "[V8.14] Exploration and return-home complete." | tee -a "${LOG}"
echo "[V8.14] Gazebo/RViz will stay open for observation." | tee -a "${LOG}"
echo "[V8.14] Emergency stop command: cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_14.sh" | tee -a "${LOG}"
start="$(date +%s)"
end=$((start + HOLD_SEC))
interrupted=NO
while [ "$(date +%s)" -lt "${end}" ]; do
  remaining=$((end - $(date +%s)))
  rviz_alive=NO
  gzclient_alive=NO
  [[ "${RVIZ_PID}" =~ ^[0-9]+$ ]] && kill -0 "${RVIZ_PID}" >/dev/null 2>&1 && rviz_alive=YES
  [[ "${GZCLIENT_PID}" =~ ^[0-9]+$ ]] && kill -0 "${GZCLIENT_PID}" >/dev/null 2>&1 && gzclient_alive=YES
  robot_pose="$(timeout 3 ros2 topic echo --once /odom 2>/dev/null | awk '/position:/ {p=1} p && /x:/ {x=$2} p && /y:/ {y=$2; exit} END {if (x != \"\" || y != \"\") printf \"x=%s,y=%s\", x, y; else print \"UNKNOWN\"}' || echo UNKNOWN)"
  echo "[V8.14][VISUAL_HOLD] remaining=${remaining} rviz_alive=${rviz_alive} gzclient_alive=${gzclient_alive} robot_pose=${robot_pose}" | tee -a "${LOG}"
  sleep 10 || { interrupted=YES; break; }
done
cat >"${MD}" <<EOF
final_visual_hold_started=YES
final_visual_hold_sec=${HOLD_SEC}
final_visual_hold_interrupted=${interrupted}
stop_after_summary=${V8_14_STOP_AFTER_SUMMARY:-NO}
processes_left_running=$([ "${V8_14_STOP_AFTER_SUMMARY:-NO}" = "YES" ] && echo NO || echo YES)
EOF
cat "${MD}"
