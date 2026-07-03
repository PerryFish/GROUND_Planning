#!/usr/bin/env bash
set -u
set -o pipefail

cat <<'EOF'
Terminal 1: staged Gazebo + Spawn + SLAM + Nav2
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_staged_visual_core_v3.sh

Terminal 2: RViz
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_rviz_staged_visual_v3.sh

Terminal 3: manual goal
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_manual_goal_staged_visual_v3.sh

Terminal 4: explore_lite
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_m_explore_staged_visual_v3.sh

Logs
cat /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/tb3_staged_visual_core_v3_summary.md
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/stage_A_gazebo_factory_gui.log
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/stage_C_spawn_turtlebot3.log
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/stage_E_nav2.log
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/m_explore_staged_visual_v3.log
EOF
