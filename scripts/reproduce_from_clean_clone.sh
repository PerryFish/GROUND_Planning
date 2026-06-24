#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORKSPACE_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [ ! -d "${WORKSPACE_ROOT}/ros2_ws/src/m-explore-ros2" ] || [ ! -f "${WORKSPACE_ROOT}/README.md" ]; then
  echo "ERROR: run this script from the cloned repository or keep scripts/ inside the repository." >&2
  exit 1
fi

echo "WORKSPACE_ROOT=${WORKSPACE_ROOT}"
bash "${WORKSPACE_ROOT}/scripts/install_ground_explore_deps.sh"
bash "${WORKSPACE_ROOT}/scripts/build_ground_explore.sh"

echo
echo "Build/reproduction setup finished."
echo "Topic checks require the simulator stack to be running. Use:"
echo "  bash scripts/run_tb3_nav2_slam.sh"
echo "  bash scripts/run_m_explore.sh"
echo "  bash scripts/run_rviz.sh"
echo
echo "After the stack is running, verify with:"
echo "  bash scripts/check_ground_explore_topics.sh"
echo "  bash scripts/run_smoke_test_180s.sh"
