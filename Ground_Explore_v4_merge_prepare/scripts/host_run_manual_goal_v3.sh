#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries" "${RUN_DIR}/ros-log"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
SUMMARY="${RUN_DIR}/manual_goal_v3_summary.md"
ACTION_LOG="${RUN_DIR}/logs/manual_goal_v3_action.log"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/manual_goal_v3_env.log" 2>&1 || true
export HOME="/home/nuaa"
export ROS_LOG_DIR="${RUN_DIR}/ros-log"

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }
tf_ok() {
  local parent="$1" child="$2" log="${RUN_DIR}/logs/manual_goal_v3_tf_${parent}_${child}.log"
  timeout 6 ros2 run tf2_ros tf2_echo "${parent}" "${child}" >"${log}" 2>&1 && grep -q "Translation:" "${log}"
}
get_tf_pose() {
  local target="$1" tf_file="${RUN_DIR}/logs/manual_goal_v3_pose_${target}.log"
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

precheck_ready=FAIL
costmap_out_of_bounds=NO
if rg -qi "Robot is out of bounds of the costmap|Sensor origin .*out of map bounds" "${RUN_DIR}/logs" "${RUN_DIR}/ros-log" 2>/dev/null; then
  costmap_out_of_bounds=YES
fi
if topic_exists /map && topic_exists /scan && topic_exists /odom &&
   { tf_ok map base_footprint || tf_ok map base_link; } &&
   lifecycle_active /controller_server && lifecycle_active /planner_server && lifecycle_active /bt_navigator &&
   action_exists /navigate_to_pose && [ "${costmap_out_of_bounds}" = "NO" ]; then
  precheck_ready=PASS
fi

manual_goal_pose=NONE
goal_yaml=""
pose="$(get_tf_pose base_footprint)"
[ -n "${pose}" ] || pose="$(get_tf_pose base_link)"
if [ -n "${pose}" ]; then
  read -r rx ry ryaw <<<"${pose}"
  for d in 0.30 0.20 0.00; do
    if [ "${d}" = "0.00" ]; then
      line="$(awk -v x="${rx}" -v y="${ry}" -v yaw="${ryaw}" 'BEGIN {yaw=yaw+0.35; z=sin(yaw/2); w=cos(yaw/2); printf "%.4f %.4f %.6f %.6f %.6f", x, y, yaw, z, w}')"
    else
      line="$(awk -v x="${rx}" -v y="${ry}" -v yaw="${ryaw}" -v d="${d}" 'BEGIN {gx=x+d*cos(yaw); gy=y+d*sin(yaw); z=sin(yaw/2); w=cos(yaw/2); printf "%.4f %.4f %.6f %.6f %.6f", gx, gy, yaw, z, w}')"
    fi
    read -r gx gy gyaw gz gw <<<"${line}"
    if awk -v x="${gx}" -v y="${gy}" 'BEGIN {exit !((x >= 0.05) && (y >= 0.05))}'; then
      manual_goal_pose="${gx},${gy},${gyaw}"
      goal_yaml="{pose: {header: {frame_id: 'map'}, pose: {position: {x: ${gx}, y: ${gy}, z: 0.0}, orientation: {z: ${gz}, w: ${gw}}}}}"
      break
    fi
  done
fi

manual_goal_accepted=FAIL
nav2_plan_seen=FAIL
cmd_vel_nonzero_seen=FAIL
cmd_vel_nav_nonzero_seen=FAIL
odom_moved_distance_m=0
nav2_result=UNKNOWN
: >"${ACTION_LOG}"
initial_odom="$(read_odom_xy)"
if [ "${precheck_ready}" = "PASS" ] && [ -n "${goal_yaml}" ]; then
  timeout 75 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose "${goal_yaml}" --feedback >"${ACTION_LOG}" 2>&1 &
  ACTION_PID="$!"
else
  ACTION_PID=""
fi

for _ in $(seq 1 12); do
  sleep 5
  grep -Eiq "Goal accepted|accepted" "${ACTION_LOG}" && manual_goal_accepted=PASS
  grep -Eiq "feedback|distance_remaining|navigation_time" "${ACTION_LOG}" && nav2_plan_seen=PASS
  timeout 3 ros2 topic echo /plan --once >"${RUN_DIR}/logs/manual_goal_v3_plan_sample.log" 2>/dev/null && nav2_plan_seen=PASS
  if topic_exists /cmd_vel && cmd_vel_nonzero /cmd_vel; then cmd_vel_nonzero_seen=PASS; fi
  if topic_exists /cmd_vel_nav && cmd_vel_nonzero /cmd_vel_nav; then cmd_vel_nav_nonzero_seen=PASS; fi
done
[ -n "${ACTION_PID}" ] && wait "${ACTION_PID}" >/dev/null 2>&1 || true

final_odom="$(read_odom_xy)"
if [ -n "${initial_odom}" ] && [ -n "${final_odom}" ]; then
  odom_moved_distance_m="$(awk -v a="${initial_odom}" -v b="${final_odom}" 'BEGIN {split(a,p," "); split(b,q," "); dx=q[1]-p[1]; dy=q[2]-p[2]; printf "%.4f", sqrt(dx*dx+dy*dy)}')"
fi
grep -Eiq "SUCCEEDED|succeeded" "${ACTION_LOG}" && nav2_result=SUCCEEDED
grep -Eiq "FAILED|ABORTED|CANCELED|rejected" "${ACTION_LOG}" && nav2_result=FAILED

manual_goal_v3=FAIL
root_cause="Manual goal did not close accepted/plan/cmd_vel/odom chain."
if [ "${precheck_ready}" = "FAIL" ]; then
  root_cause="Precheck failed; map/scan/odom/map-to-base/Nav2/costmap gate is incomplete."
elif [ "${manual_goal_accepted}" = "PASS" ] && [ "${nav2_plan_seen}" = "PASS" ] && { [ "${cmd_vel_nonzero_seen}" = "PASS" ] || [ "${cmd_vel_nav_nonzero_seen}" = "PASS" ]; } && awk -v d="${odom_moved_distance_m}" 'BEGIN {exit !(d >= 0.10)}'; then
  manual_goal_v3=PASS
  root_cause="Manual goal was accepted, planned, commanded velocity, and moved odom."
elif [ "${manual_goal_accepted}" = "PASS" ] || [ "${nav2_plan_seen}" = "PASS" ]; then
  manual_goal_v3=PARTIAL
  root_cause="Manual goal partially reached Nav2, but motion evidence was incomplete."
fi

cat >"${SUMMARY}" <<EOF
# Manual Goal V3 Summary

Generated: $(date -Is)

precheck_ready=${precheck_ready}
costmap_out_of_bounds=${costmap_out_of_bounds}
manual_goal_pose=${manual_goal_pose}
manual_goal_accepted=${manual_goal_accepted}
nav2_plan_seen=${nav2_plan_seen}
cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen}
cmd_vel_nav_nonzero_seen=${cmd_vel_nav_nonzero_seen}
odom_moved_distance_m=${odom_moved_distance_m}
nav2_result=${nav2_result}
manual_goal_v3=${manual_goal_v3}
root_cause=${root_cause}
EOF
cat "${SUMMARY}"
