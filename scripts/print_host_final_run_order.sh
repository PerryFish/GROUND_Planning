#!/usr/bin/env bash
set -u
set -o pipefail

cat <<'EOF'
第一步：官方候选启动：
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_candidate_nav2_visual_final.sh

第二步：如果第一步 FAIL，运行 split fallback：
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_split_fallback_final.sh

第三步：看 ROS graph：
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/snapshot_host_ros_graph_final.sh && cat test-log/latest/host_ros_graph_snapshot_final.md

第四步：manual goal：
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_manual_goal_final.sh

第五步：explore_lite：
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_explore_lite_final.sh

第六步：把这些 summary 发给 ChatGPT：
cat /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/host_candidate_nav2_visual_final_summary.md
cat /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/host_split_fallback_final_summary.md 2>/dev/null || true
cat /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/host_manual_goal_final_summary.md 2>/dev/null || true
cat /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/host_explore_lite_final_summary.md 2>/dev/null || true

可选：自动分析下一步：
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/analyze_host_final_logs.sh
EOF
