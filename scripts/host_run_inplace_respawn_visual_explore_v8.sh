#!/usr/bin/env bash
set -u
set -o pipefail
cd /home/nuaa/ZHY/Ground_Explore_v4 || exit 2
exec bash scripts/host_run_bounded_physics_first_visual_explore_v8.sh "$@"
