#!/usr/bin/env bash
set -u
set -o pipefail

cat <<'EOF'
唯一建议命令：
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_full_visual_explore_pipeline.sh

运行结束后只需要发：
cat /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/HOST_FULL_PIPELINE_FINAL_SUMMARY.md

或者上传：
/home/nuaa/ZHY/Ground_Explore_v4/latest_host_full_visual_explore_package.tar.gz
EOF
