#!/usr/bin/env bash
set -u

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
cd "$ROOT" || exit 1
mkdir -p real_bags

TOPICS=("/livox/lidar" "/livox/imu" "/camera/color/image_raw" "/camera/color/camera_info" "/camera/depth/image_rect_raw" "/camera/depth/camera_info" "/odom" "/tf" "/tf_static")
echo "Checking requested topics before recording..."
if command -v ros2 >/dev/null 2>&1; then
  topic_list="$(timeout 8s ros2 topic list 2>/dev/null || true)"
else
  topic_list=""
  echo "WARN: ros2 command not found; cannot pre-check topic existence."
fi

missing=()
for topic in "${TOPICS[@]}"; do
  if ! grep -Fxq "$topic" <<< "$topic_list"; then
    missing+=("$topic")
  fi
done

if [ "${#missing[@]}" -gt 0 ]; then
  echo "WARN: These topics are not visible right now:"
  printf '  %s\n' "${missing[@]}"
  echo "Recording can still start; rosbag2 may subscribe when topics appear."
fi

OUT="real_bags/raw_sensor_$(date +%Y%m%d_%H%M%S)"
RECORD_TIMEOUT_SEC="${RECORD_TIMEOUT_SEC:-180}"
echo "Output: $OUT"
echo "RECORD_TIMEOUT_SEC=$RECORD_TIMEOUT_SEC. Set a different value before running if needed."
timeout "$RECORD_TIMEOUT_SEC"s ros2 bag record \
  /livox/lidar \
  /livox/imu \
  /camera/color/image_raw \
  /camera/color/camera_info \
  /camera/depth/image_rect_raw \
  /camera/depth/camera_info \
  /odom \
  /tf \
  /tf_static \
  -o "$OUT"
