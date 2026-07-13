#!/bin/bash
# 用法：./save_drift_window.sh  <整条.bag>  <漂移发生时刻（ros::Time）>  <前向秒数>  <后向秒数>
# 例：./save_drift_window.sh  hilti.bag  1649855677.6  10  5
set -e
bag=${1:? "请给整条 bag"}
t_drift=${2:? "请给漂移时刻（ros time）"}
pre=${3:-10}                 # 默认前 10 s
post=${4:-5}                 # 默认后 5 s

start=$(echo "$t_drift - $pre" | bc -l)
duration=$(echo "$pre + $post" | bc -l)

outdir="$HOME/drift_windows"
mkdir -p "$outdir"
outbag="$outdir/drift_${t_drift}_${pre}s_pre_${post}s_post.bag"

echo "=== 截取窗口 ==="
echo "  整条 bag : $bag"
echo "  漂移时刻 : $t_drift"
echo "  截取起止 : $start → +$duration s"
echo "  输出文件 : $outbag"

rosbag filter "$bag" "$outbag" \
  "t.to_sec() >= $start and t.to_sec() <= $start + $duration"

echo "=== 校验帧数 ==="
rosbag info "$outbag" | grep -E "(messages:|duration:)"

echo "=== 完成 ==="
