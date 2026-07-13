#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
SUMMARY="${LATEST}/manual_goal_host_visual_v2_summary.md"
REPORT="${ROOT}/reports/H6_manual_goal_host_visual_v2.md"
ACTION_LOG="${LATEST}/manual_goal_host_visual_v2_action.log"

mkdir -p "${LATEST}" "${ROOT}/reports"
# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_visual_v2.sh" >"${LATEST}/manual_goal_host_visual_v2_env.log" 2>&1 || true

topic_exists() { timeout 5 ros2 topic list 2>/dev/null | grep -Fxq "$1"; }
action_exists() { timeout 5 ros2 action list 2>/dev/null | grep -Fxq "$1"; }
lifecycle_active() { timeout 5 ros2 lifecycle get "$1" 2>/dev/null | grep -qi "active"; }

get_tf_pose() {
  local target="$1"
  local tf_file="/tmp/ground_explore_h6_tf_${target//\//_}.$$"
  timeout 6 ros2 run tf2_ros tf2_echo map "${target}" >"${tf_file}" 2>&1 || true
  awk '
    /Translation:/ {
      gsub(/\[/, "", $3); gsub(/,/, "", $3); gsub(/,/, "", $4);
      x=$3; y=$4;
    }
    /RPY \(radian\)/ {
      line=$0; sub(/^.*\[/, "", line); sub(/\].*$/, "", line);
      split(line, a, ","); yaw=a[3]; gsub(/^ +| +$/, "", yaw);
    }
    END { if (x != "" && y != "" && yaw != "") printf "%s %s %s\n", x, y, yaw; }' "${tf_file}"
}

core_ready="FAIL"
if topic_exists "/scan" && topic_exists "/odom" && topic_exists "/tf" && topic_exists "/map" && action_exists "/navigate_to_pose" && lifecycle_active "/controller_server" && lifecycle_active "/planner_server" && lifecycle_active "/bt_navigator"; then
  core_ready="PASS"
fi

pose="$(get_tf_pose base_footprint)"
base_frame="base_footprint"
if [ -z "${pose}" ]; then
  pose="$(get_tf_pose base_link)"
  base_frame="base_link"
fi

manual_goal_pose="NONE"
goal_yaml=""
if [ -n "${pose}" ]; then
  read -r robot_x robot_y robot_yaw <<<"${pose}"
  for dist in 0.4 0.25; do
    goal_line="$(awk -v x="${robot_x}" -v y="${robot_y}" -v yaw="${robot_yaw}" -v d="${dist}" 'BEGIN {
      gx=x + d*cos(yaw); gy=y + d*sin(yaw); z=sin(yaw/2.0); w=cos(yaw/2.0);
      printf "%.4f %.4f %.6f %.6f %.6f", gx, gy, yaw, z, w;
    }')"
    read -r gx gy gyaw gz gw <<<"${goal_line}"
    manual_goal_pose="${gx},${gy},${gyaw}"
    goal_yaml="{pose: {header: {frame_id: 'map'}, pose: {position: {x: ${gx}, y: ${gy}, z: 0.0}, orientation: {z: ${gz}, w: ${gw}}}}}"
    break
  done
fi

read_odom_xy() {
  timeout 8 ros2 topic echo /odom --once 2>/dev/null | awk '
    /position:/ {pos=1}
    pos && /^[[:space:]]*x:/ && x=="" {x=$2}
    pos && /^[[:space:]]*y:/ && y=="" {y=$2}
    END {if (x != "" && y != "") print x, y}'
}

initial_odom="$(read_odom_xy)"
: >"${ACTION_LOG}"
if [ "${core_ready}" = "PASS" ] && [ -n "${goal_yaml}" ]; then
  timeout 65 ros2 action send_goal /navigate_to_pose nav2_msgs/action/NavigateToPose "${goal_yaml}" --feedback >"${ACTION_LOG}" 2>&1 &
  ACTION_PID=$!
else
  ACTION_PID=""
fi

nav2_plan_seen="FAIL"
cmd_vel_nonzero_seen="FAIL"
cmd_vel_nav_nonzero_seen="FAIL"
for _ in $(seq 1 12); do
  sleep 5
  timeout 3 ros2 topic echo /plan --once >/tmp/ground_explore_h6_plan.$$ 2>/dev/null && nav2_plan_seen="PASS"
  timeout 3 ros2 topic echo /cmd_vel --once 2>/dev/null | awk '
    /linear:/ {lin=1; ang=0}
    /angular:/ {lin=0; ang=1}
    lin && /^[[:space:]]*x:/ {lx=$2}
    ang && /^[[:space:]]*z:/ {az=$2}
    END {exit !(((lx+0) != 0) || ((az+0) != 0))}' && cmd_vel_nonzero_seen="PASS"
  if topic_exists "/cmd_vel_nav"; then
    timeout 3 ros2 topic echo /cmd_vel_nav --once 2>/dev/null | awk '
      /linear:/ {lin=1; ang=0}
      /angular:/ {lin=0; ang=1}
      lin && /^[[:space:]]*x:/ {lx=$2}
      ang && /^[[:space:]]*z:/ {az=$2}
      END {exit !(((lx+0) != 0) || ((az+0) != 0))}' && cmd_vel_nav_nonzero_seen="PASS"
  fi
done

if [ -n "${ACTION_PID}" ]; then
  wait "${ACTION_PID}" >/dev/null 2>&1 || true
fi

final_odom="$(read_odom_xy)"
odom_moved_distance_m="0"
if [ -n "${initial_odom}" ] && [ -n "${final_odom}" ]; then
  odom_moved_distance_m="$(awk -v a="${initial_odom}" -v b="${final_odom}" 'BEGIN {
    split(a, p, " "); split(b, q, " "); dx=q[1]-p[1]; dy=q[2]-p[2]; printf "%.4f", sqrt(dx*dx+dy*dy);
  }')"
fi

manual_goal_accepted="$(grep -Eiq "Goal accepted|accepted" "${ACTION_LOG}" && echo PASS || echo FAIL)"
nav2_result="UNKNOWN"
grep -Eiq "SUCCEEDED|Goal succeeded|succeeded" "${ACTION_LOG}" && nav2_result="SUCCEEDED"
grep -Eiq "FAILED|ABORTED|CANCELED|rejected" "${ACTION_LOG}" && nav2_result="FAILED"

manual_goal_host_visual_v2="FAIL"
root_cause="Manual goal visual v2 did not complete accepted goal, plan, cmd_vel, and odom movement."
if [ "${core_ready}" = "FAIL" ]; then
  root_cause="Core prerequisites are not ready, so manual goal cannot be valid."
elif [ -z "${goal_yaml}" ]; then
  root_cause="map to base TF was unavailable, so no goal was sent."
elif [ "${manual_goal_accepted}" = "PASS" ] && [ "${nav2_plan_seen}" = "PASS" ] && [ "${cmd_vel_nonzero_seen}" = "PASS" ] && awk -v d="${odom_moved_distance_m}" 'BEGIN {exit !(d >= 0.10)}'; then
  manual_goal_host_visual_v2="PASS"
  root_cause="Manual goal accepted, plan appeared, cmd_vel was nonzero, and odom moved."
elif [ "${manual_goal_accepted}" = "PASS" ] || [ "${nav2_plan_seen}" = "PASS" ] || [ "${cmd_vel_nonzero_seen}" = "PASS" ]; then
  manual_goal_host_visual_v2="PARTIAL"
fi

cat >"${SUMMARY}" <<EOF
# Manual Goal Host Visual v2 Summary

Generated: $(date -Is)

core_ready=${core_ready}
base_frame=${base_frame}
manual_goal_pose=${manual_goal_pose}
manual_goal_accepted=${manual_goal_accepted}
nav2_plan_seen=${nav2_plan_seen}
cmd_vel_nonzero_seen=${cmd_vel_nonzero_seen}
cmd_vel_nav_nonzero_seen=${cmd_vel_nav_nonzero_seen}
odom_moved_distance_m=${odom_moved_distance_m}
nav2_result=${nav2_result}
manual_goal_host_visual_v2=${manual_goal_host_visual_v2}
root_cause=${root_cause}
EOF

cat >"${REPORT}" <<EOF
# H6 Manual Goal Host Visual v2

Generated: $(date -Is)

$(cat "${SUMMARY}")

action_log=${ACTION_LOG}
EOF

cat "${SUMMARY}"
