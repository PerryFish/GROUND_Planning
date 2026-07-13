#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
OUT="${LATEST}/host_final_next_step_analysis.md"

mkdir -p "${ROOT}/test-log"
if [ ! -e "${LATEST}" ]; then
  RUN_ID="$(date +%Y%m%d_%H%M%S)_host_final_analysis"
  RUN_DIR="${ROOT}/test-log/${RUN_ID}"
  mkdir -p "${RUN_DIR}"
  ln -s "${RUN_DIR}" "${LATEST}"
fi

value_from() {
  local file="$1"
  local key="$2"
  grep -h "^${key}=" "${file}" 2>/dev/null | tail -1 | cut -d= -f2-
}

candidate="${LATEST}/host_candidate_nav2_visual_final_summary.md"
split="${LATEST}/host_split_fallback_final_summary.md"
manual="${LATEST}/host_manual_goal_final_summary.md"
explore="${LATEST}/host_explore_lite_final_summary.md"
snapshot="${LATEST}/host_ros_graph_snapshot_final.md"

candidate_result="$(value_from "${candidate}" host_candidate_nav2_visual_final)"
candidate_next="$(value_from "${candidate}" recommended_next_step)"
split_result="$(value_from "${split}" host_split_fallback_final)"
split_next="$(value_from "${split}" recommended_next_step)"
manual_result="$(value_from "${manual}" host_manual_goal_final)"
manual_next="$(value_from "${manual}" recommended_next_step)"
explore_result="$(value_from "${explore}" host_explore_lite_final)"
explore_next="$(value_from "${explore}" recommended_next_step)"
graph_manual="$(value_from "${snapshot}" host_ros_graph_ready_for_manual_goal)"
graph_explore="$(value_from "${snapshot}" host_ros_graph_ready_for_explore)"

recommended_next_step="RUN_CANDIDATE"
root_cause="No host final summaries were found yet."
next_command="cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_candidate_nav2_visual_final.sh"

if [ "${explore_result:-}" = "PASS" ]; then
  recommended_next_step="RUN_300S_VALIDATION"
  root_cause="explore_lite has passed the short host final validation."
  next_command="cd /home/nuaa/ZHY/Ground_Explore_v4 && cat test-log/latest/host_explore_lite_final_summary.md"
elif [ -n "${explore_result:-}" ]; then
  recommended_next_step="${explore_next:-FIX_EXPLORE}"
  root_cause="$(value_from "${explore}" root_cause)"
  next_command="cd /home/nuaa/ZHY/Ground_Explore_v4 && cat test-log/latest/host_explore_lite_final_summary.md"
elif [ "${manual_result:-}" = "PASS" ]; then
  recommended_next_step="RUN_EXPLORE"
  root_cause="Manual goal passed; explore_lite is allowed."
  next_command="cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_explore_lite_final.sh"
elif [ -n "${manual_result:-}" ]; then
  recommended_next_step="${manual_next:-FIX_MANUAL_GOAL}"
  root_cause="$(value_from "${manual}" root_cause)"
  next_command="cd /home/nuaa/ZHY/Ground_Explore_v4 && cat test-log/latest/host_manual_goal_final_summary.md"
elif [ "${graph_manual:-}" = "PASS" ] || [ "${candidate_result:-}" = "PASS" ] || [ "${split_result:-}" = "PASS" ]; then
  recommended_next_step="RUN_MANUAL_GOAL"
  root_cause="Gazebo/TB3/SLAM/Nav2 graph is ready for manual goal."
  next_command="cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_manual_goal_final.sh"
elif [ "${candidate_result:-}" = "FAIL" ] && [ "${candidate_next:-}" = "RUN_SPLIT_FALLBACK" ] && [ -z "${split_result:-}" ]; then
  recommended_next_step="RUN_SPLIT_FALLBACK"
  root_cause="$(value_from "${candidate}" root_cause)"
  next_command="cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_split_fallback_final.sh"
elif [ -n "${split_result:-}" ]; then
  recommended_next_step="${split_next:-FIX_SPLIT}"
  root_cause="$(value_from "${split}" root_cause)"
  next_command="cd /home/nuaa/ZHY/Ground_Explore_v4 && cat test-log/latest/host_split_fallback_final_summary.md"
elif [ -n "${candidate_result:-}" ]; then
  recommended_next_step="${candidate_next:-RUN_SPLIT_FALLBACK}"
  root_cause="$(value_from "${candidate}" root_cause)"
  next_command="cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_split_fallback_final.sh"
fi

cat >"${OUT}" <<EOF
# Host Final Next Step Analysis

Generated: $(date -Is)

candidate_result=${candidate_result:-NONE}
candidate_next=${candidate_next:-NONE}
split_result=${split_result:-NONE}
split_next=${split_next:-NONE}
graph_ready_for_manual_goal=${graph_manual:-NONE}
graph_ready_for_explore=${graph_explore:-NONE}
manual_result=${manual_result:-NONE}
manual_next=${manual_next:-NONE}
explore_result=${explore_result:-NONE}
explore_next=${explore_next:-NONE}
recommended_next_step=${recommended_next_step}
next_command="${next_command}"
root_cause=${root_cause:-unknown}
EOF

cat "${OUT}"
