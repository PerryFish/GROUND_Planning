#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"
source "${WORKSPACE_ROOT}/scripts/_v2_benchmark_common.sh"

export GROUND_EXPLORE_ROS_DOMAIN_ID="${GROUND_EXPLORE_ROS_DOMAIN_ID:-119}"
export GROUND_EXPLORE_GAZEBO_MASTER_URI="${GROUND_EXPLORE_GAZEBO_MASTER_URI:-http://127.0.0.1:11521}"
export GROUND_EXPLORE_WORLD_FILE="${WORKSPACE_ROOT}/worlds/benchmarks/ground_large_corridor_maze.world"

echo "stop_command=cd /home/nuaa/ZHY/Ground_Explore_v2 && bash stop_v2_restore_visual_owned.sh"
exec bash "${WORKSPACE_ROOT}/run_v2_restore_visual_nokill.sh"
