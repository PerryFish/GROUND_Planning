#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}"
ENV_OUT="${RUN_DIR}/selected_ros_domain_v8_13.env"
REPORT="${RUN_DIR}/ros_domain_candidates_v8_13.md"

candidates=(188 189 190 191 192)
domain_reason=CLEAN_DOMAIN_SELECTED
if [ -n "${V8_13_ROS_DOMAIN_ID:-}" ]; then
  candidates=("${V8_13_ROS_DOMAIN_ID}")
  domain_reason=USER_OVERRIDE
fi

selected=NONE
domain_selection=FAIL
stale_domains=()
dirty_re='controller_server|planner_server|bt_navigator|behavior_server|waypoint_follower|velocity_smoother|lifecycle_manager_navigation|slam_toolbox|map_saver|global_costmap|local_costmap|(^|/)gazebo|spawn_entity|delete_entity|robot_state_publisher|explore_lite|(^|/)explore($|/)'

is_dirty_domain() {
  local nodes="$1" services="$2"
  grep -Eiq "${dirty_re}" "${nodes}" "${services}" 2>/dev/null
}

{
  echo "# ROS Domain Candidates V8.13"
  echo
  echo "generated_at=$(date -Is)"
  echo
  echo "| domain | result | reason |"
  echo "| --- | --- | --- |"
} >"${REPORT}"

for domain in "${candidates[@]}"; do
  nodes="${RUN_DIR}/ros_domain_${domain}_nodes_probe_v8_13.txt"
  services="${RUN_DIR}/ros_domain_${domain}_services_probe_v8_13.txt"
  topics="${RUN_DIR}/ros_domain_${domain}_topics_probe_v8_13.txt"
  ROS_DOMAIN_ID="${domain}" ROS_LOCALHOST_ONLY=1 timeout 5 ros2 node list >"${nodes}" 2>/dev/null || true
  ROS_DOMAIN_ID="${domain}" ROS_LOCALHOST_ONLY=1 timeout 5 ros2 service list >"${services}" 2>/dev/null || true
  ROS_DOMAIN_ID="${domain}" ROS_LOCALHOST_ONLY=1 timeout 5 ros2 topic list >"${topics}" 2>/dev/null || true
  if is_dirty_domain "${nodes}" "${services}"; then
    stale_domains+=("${domain}")
    echo "| ${domain} | DIRTY | stale Nav2/SLAM/Gazebo graph |" >>"${REPORT}"
    continue
  fi
  selected="${domain}"
  domain_selection=PASS
  echo "| ${domain} | CLEAN | selected |" >>"${REPORT}"
  break
done

if [ "${domain_reason}" = USER_OVERRIDE ] && [ "${selected}" = NONE ]; then
  selected="${candidates[0]}"
  domain_selection=PASS
fi

stale_join="$(IFS=,; echo "${stale_domains[*]:-}")"
[ -n "${stale_join}" ] || stale_join=NONE
cat >"${ENV_OUT}" <<EOF
selected_ros_domain_id=${selected}
domain_selection=${domain_selection}
domain_reason=${domain_reason}
stale_graph_domains_detected=${stale_join}
EOF
{
  echo
  echo "selected_ros_domain_id=${selected}"
  echo "domain_selection=${domain_selection}"
  echo "domain_reason=${domain_reason}"
  echo "stale_graph_domains_detected=${stale_join}"
} >>"${REPORT}"
cat "${ENV_OUT}"
[ "${domain_selection}" = PASS ]
