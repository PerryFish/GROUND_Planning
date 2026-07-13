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
  RUN_ID="$(date +%Y%m%d_%H%M%S)_host_manual_goal_final"
  RUN_DIR="${ROOT}/test-log/${RUN_ID}"
  mkdir -p "${RUN_DIR}"
  ln -s "${RUN_DIR}" "${LATEST}"
fi
mkdir -p "${LATEST}/ros-log"
SUMMARY="${LATEST}/host_manual_goal_final_summary.md"
ACTION_LOG="${LATEST}/host_manual_goal_final_action.log"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${LATEST}/host_manual_goal_env.log" 2>&1 || true
export ROS_LOG_DIR="${LATEST}/ros-log"

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
get_snapshot_value() {
  local key="$1"
  grep -h "^${key}=" "${LATEST}/host_ros_graph_snapshot_final.md" 2>/dev/null | tail -1 | cut -d= -f2-
}
get_tf_pose() {
  local target="$1"
  local tf_file="${LATEST}/host_manual_goal_tf_${target}.log"
  timeout 6 ros2 run tf2_ros tf2_echo map "${target}" >"${tf_file}" 2>&1 || true
  awk '/Translation:/ {gsub(/\[/,"",$3); gsub(/,/,"",$3); gsub(/,/,"",$4); x=$3; y=$4}
       /RPY \(radian\)/ {line=$0; sub(/^.*\[/,"",line); sub(/\].*$/,"",line); split(line,a,","); yaw=a[3]; gsub(/^ +| +$/,"",yaw)}
       END {if (x != "" && y != "" && yaw != "") print x, y, yaw}' "${tf_file}"
}
read_odom_xy() {
  timeout 8 ros2 topic echo /odom --once 2>/dev/null | awk '/position:/ {p=1} p && /^[[:space:]]*x:/ && x=="" {x=$2} p && /^[[:space:]]*y:/ && y=="" {y=$2} END {if (x != "" && y != "") print x, y}'
}
cmd_vel_nonzero() {
  local topic="$1"
  timeout 3 ros2 topic echo "${topic}" --once 2>/dev/null |
    awk '/linear:/ {lin=1; ang=0} /angular:/ {lin=0; ang=1} lin && /^[[:space:]]*x:/ {lx=$2} ang && /^[[:space:]]*z:/ {az=$2} END {exit !(((lx+0)!=0)||((az+0)!=0))}'
}

bash "${ROOT}/scripts/snapshot_host_ros_graph_final.sh" >"${LATEST}/host_manual_goal_precheck_snapshot.log" 2>&1 || true

precheck_ready=FAIL
if [ "$(get_snapshot_value scan_topic)" = "PASS" ] &&
   [ "$(get_snapshot_value odom_topic)" = "PASS" ] &&
   [ "$(get_snapshot_value tf_map_base)" = "PASS" ] &&
   [ "$(get_snapshot_value nav2_lifecycle_active)" = "PASS" ] &&
   [ "$(get_snapshot_value navigate_to_pose_action)" = "PASS" ]; then
  precheck_ready=PASS
fi

manual_goal_pose=NONE
goal_yaml=""
pose="$(get_tf_pose base_footprint)"
[ -n "${pose}" ] || pose="$(get_tf_pose base_link)"
if [ -n "${pose}" ]; then
  read -r rx ry ryaw <<<"${pose}"
  line="$(awk -v x="${rx}" -v y="${ry}" -v yaw="${ryaw}" -v d="${GROUND_EXPLORE_MANUAL_GOAL_DISTANCE:-0.35}" 'BEGIN {gx=x+d*cos(yaw); gy=y+d*sin(yaw); z=sin(yaw/2); w=cos(yaw/2); printf "%.4f %.4f %.6f %.6f %.6f", gx, gy, yaw, z, w}')"
  read -r gx gy gyaw gz gw <<<"${line}"
  manual_goal_pose="${gx},${gy},${gyaw}"
  goal_yaml="{pose: {header: {frame_id: 'map'}, pose: {position: {x: ${gx}, y: ${gy}, z: 0.0}, orientation: {z: ${gz}, w: ${gw}}}}}"
fi

manual_goal_accepted=FAIL
nav2_plan_seen=FAIL
cmd_vel_nonzero_seen=FAIL
cmd_vel_nav_nonzero_seen=FAIL
nav2_result=UNKNOWN
odom_moved_distance_m=0
: >"${ACTION_LOG}"

initial_odom="$(read_odom_xy)"
if [ "${precheck_ready}" = "PASS" ] && [ -n "${goal_yaml}" ]; then
  timeout 70 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose "${goal_yaml}" --feedback >"${ACTION_LOG}" 2>&1 &
  ACTION_PID="$!"
else
  ACTION_PID=""
fi

for _ in $(seq 1 12); do
  sleep 5
  grep -Eiq "Goal accepted|accepted" "${ACTION_LOG}" && manual_goal_accepted=PASS
  timeout 3 ros2 topic echo /plan --once >/tmp/ground_explore_host_plan.$$ 2>/dev/null && nav2_plan_seen=PASS
  if topic_exists /cmd_vel && cmd_vel_nonzero /cmd_vel; then
    cmd_vel_nonzero_seen=PASS
  fi
  if topic_exists /cmd_vel_nav && cmd_vel_nonzero /cmd_vel_nav; then
    cmd_vel_nav_nonzero_seen=PASS
  fi
done
[ -n "${ACTION_PID}" ] && wait "${ACTION_PID}" >/dev/null 2>&1 || true

if ! grep -Eiq "Goal accepted|accepted" "${ACTION_LOG}" && [ "${precheck_ready}" = "PASS" ] && [ -n "${pose}" ]; then
  read -r rx ry ryaw <<<"${pose}"
  line="$(awk -v x="${rx}" -v y="${ry}" -v yaw="${ryaw}" 'BEGIN {d=0.25; gx=x+d*cos(yaw); gy=y+d*sin(yaw); z=sin(yaw/2); w=cos(yaw/2); printf "%.4f %.4f %.6f %.6f %.6f", gx, gy, yaw, z, w}')"
  read -r gx gy gyaw gz gw <<<"${line}"
  manual_goal_pose="${gx},${gy},${gyaw}"
  goal_yaml="{pose: {header: {frame_id: 'map'}, pose: {position: {x: ${gx}, y: ${gy}, z: 0.0}, orientation: {z: ${gz}, w: ${gw}}}}}"
  : >"${ACTION_LOG}"
  timeout 70 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose "${goal_yaml}" --feedback >"${ACTION_LOG}" 2>&1 &
  ACTION_PID="$!"
  for _ in $(seq 1 12); do
    sleep 5
    grep -Eiq "Goal accepted|accepted" "${ACTION_LOG}" && manual_goal_accepted=PASS
    timeout 3 ros2 topic echo /plan --once >/tmp/ground_explore_host_plan_retry.$$ 2>/dev/null && nav2_plan_seen=PASS
    if topic_exists /cmd_vel && cmd_vel_nonzero /cmd_vel; then
      cmd_vel_nonzero_seen=PASS
    fi
    if topic_exists /cmd_vel_nav && cmd_vel_nonzero /cmd_vel_nav; then
      cmd_vel_nav_nonzero_seen=PASS
    fi
  done
  wait "${ACTION_PID}" >/dev/null 2>&1 || true
fi

final_odom="$(read_odom_xy)"
if [ -n "${initial_odom}" ] && [ -n "${final_odom}" ]; then
  odom_moved_distance_m="$(awk -v a="${initial_odom}" -v b="${final_odom}" 'BEGIN {split(a,p," "); split(b,q," "); dx=q[1]-p[1]; dy=q[2]-p[2]; printf "%.4f", sqrt(dx*dx+dy*dy)}')"
fi
grep -Eiq "SUCCEEDED|succeeded" "${ACTION_LOG}" && nav2_result=SUCCEEDED
grep -Eiq "FAILED|ABORTED|CANCELED|rejected" "${ACTION_LOG}" && nav2_result=FAILED

host_manual_goal_final=FAIL
recommended_next_step=FIX_NAV2
root_cause="Manual goal did not close accepted/plan/cmd_vel/odom chain."
if [ "${precheck_ready}" = "FAIL" ]; then
  recommended_next_step=FIX_TF
  root_cause="Precheck failed; scan/odom/map TF/Nav2 action chain is incomplete."
elif [ "${manual_goal_accepted}" = "PASS" ] && [ "${nav2_plan_seen}" = "PASS" ] && [ "${cmd_vel_nonzero_seen}" = "PASS" ] && awk -v d="${odom_moved_distance_m}" 'BEGIN {exit !(d >= 0.10)}'; then
  host_manual_goal_final=PASS
  recommended_next_step=RUN_EXPLORE
  root_cause="Manual goal was accepted, planned, commanded velocity, and moved odom."
elif [ "${cmd_vel_nonzero_seen}" = "PASS" ] && awk -v d="${odom_moved_distance_m}" 'BEGIN {exit !(d < 0.10)}'; then
  host_manual_goal_final=PARTIAL
  recommended_next_step=FIX_ODOM
  root_cause="Nav2 commanded velocity but odom did not move enough."
elif [ "${manual_goal_accepted}" = "PASS" ] && [ "${nav2_plan_seen}" = "PASS" ]; then
  host_manual_goal_final=PARTIAL
  recommended_next_step=FIX_CMDVEL
  root_cause="Nav2 accepted and planned, but no nonzero cmd_vel was observed."
fi

cat >"${SUMMARY}" <<EOF
# Host Manual Goal Final Summary

Generated: $(date -Is)

precheck_ready=${precheck_ready}
manual_goal_pose=${manual_goal_pose}
manual_goal_accepted=${manual_goal_accepted}
nav2_plan_seen=${nav2_plan_seen}
cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen}
cmd_vel_nav_nonzero_seen=${cmd_vel_nav_nonzero_seen}
odom_moved_distance_m=${odom_moved_distance_m}
nav2_result=${nav2_result}
host_manual_goal_final=${host_manual_goal_final}
recommended_next_step=${recommended_next_step}
root_cause=${root_cause}
EOF
cat "${SUMMARY}"
