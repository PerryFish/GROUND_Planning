#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${ROOT}/test-log/latest}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}"
ENV_OUT="${RUN_DIR}/selected_ros_domain_v8_12.env"
REPORT="${RUN_DIR}/ros_domain_candidates_v8_12.md"

stale_domains=()
selected=""
domain_selection=FAIL
domain_reason=NO_CLEAN_DOMAIN
candidates=(188 189 190 191 192)

if [ -n "${V8_12_ROS_DOMAIN_ID:-}" ]; then
  candidates=("${V8_12_ROS_DOMAIN_ID}")
  domain_reason=USER_OVERRIDE
elif [ -n "${GROUND_EXPLORE_ROS_DOMAIN_ID:-}" ]; then
  candidates=("${GROUND_EXPLORE_ROS_DOMAIN_ID}")
  domain_reason=USER_OVERRIDE
fi

is_dirty_snapshot() {
  grep -Eiq 'controller_server|planner_server|bt_navigator|lifecycle_manager_navigation|slam_toolbox|gazebo|spawn_entity|robot_state_publisher' "$1"
}

{
  echo "# ROS Domain Candidates V8.12"
  echo
  echo "generated_at=$(date -Is)"
  echo
  echo "| domain | result | reason |"
  echo "| --- | --- | --- |"
} >"${REPORT}"

for domain in "${candidates[@]}"; do
  snap="${RUN_DIR}/ros_domain_${domain}_probe_v8_12.txt"
  {
    echo "domain=${domain}"
    echo "nodes"
    ROS_DOMAIN_ID="${domain}" ROS_LOCALHOST_ONLY=1 timeout 5 ros2 node list 2>/dev/null || true
    echo "services"
    ROS_DOMAIN_ID="${domain}" ROS_LOCALHOST_ONLY=1 timeout 5 ros2 service list 2>/dev/null || true
  } >"${snap}"
  if is_dirty_snapshot "${snap}"; then
    stale_domains+=("${domain}")
    echo "| ${domain} | DIRTY | stale graph service/node found |" >>"${REPORT}"
    continue
  fi
  selected="${domain}"
  domain_selection=PASS
  [ "${domain_reason}" = USER_OVERRIDE ] || domain_reason=CLEAN_DOMAIN_SELECTED
  echo "| ${domain} | CLEAN | selected |" >>"${REPORT}"
  break
done

if [ -z "${V8_12_ROS_DOMAIN_ID:-}" ] && [ -z "${GROUND_EXPLORE_ROS_DOMAIN_ID:-}" ]; then
  audit_domain=158
  snap="${RUN_DIR}/ros_domain_${audit_domain}_probe_v8_12.txt"
  {
    echo "domain=${audit_domain}"
    echo "nodes"
    ROS_DOMAIN_ID="${audit_domain}" ROS_LOCALHOST_ONLY=1 timeout 5 ros2 node list 2>/dev/null || true
    echo "services"
    ROS_DOMAIN_ID="${audit_domain}" ROS_LOCALHOST_ONLY=1 timeout 5 ros2 service list 2>/dev/null || true
  } >"${snap}"
  if is_dirty_snapshot "${snap}"; then
    case ",${stale_domains[*]}," in *",${audit_domain},"*) ;; *) stale_domains+=("${audit_domain}") ;; esac
    echo "| ${audit_domain} | DIRTY | audited legacy domain |" >>"${REPORT}"
  else
    echo "| ${audit_domain} | CLEAN | audited legacy domain |" >>"${REPORT}"
  fi
fi

if [ -z "${selected}" ] && [ "${domain_reason}" = USER_OVERRIDE ]; then
  selected="${candidates[0]}"
  domain_selection=PASS
  domain_reason=USER_OVERRIDE
fi
if [ -z "${selected}" ]; then selected=NONE; fi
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
