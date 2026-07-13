#!/bin/bash
# 快速诊断脚本：检查 dual_camera_system 相关配置和参数

set -e

WORKSPACE="/home/nuaa/AAV_Project/LZP/catkin_ws"
FAST_LIVO_DIR="$WORKSPACE/src/FAST-LIVO2"

echo "=========================================="
echo "FAST-LIVO2 dual_camera_system 诊断脚本"
echo "=========================================="
echo ""

# 1. 检查编译状态
echo "[1/6] 检查编译状态..."
if [ -f "$WORKSPACE/devel/lib/fast_livo/dual_camera_system" ]; then
    echo "  ✓ dual_camera_system 可执行文件存在"
    file "$WORKSPACE/devel/lib/fast_livo/dual_camera_system" | grep -q "ELF" && echo "  ✓ 是有效的 ELF 可执行文件"
else
    echo "  ✗ 未找到 dual_camera_system 可执行文件，请先编译！"
    exit 1
fi
echo ""

# 2. 检查配置文件
echo "[2/6] 检查配置文件..."
for config in "down_cam.yaml" "down_cam1.yaml"; do
    if [ -f "$FAST_LIVO_DIR/config/$config" ]; then
        echo "  ✓ 找到 config/$config"
        # 检查关键参数
        if grep -q "min_z:" "$FAST_LIVO_DIR/config/$config"; then
            echo "    ✓ 包含 min_z 参数"
        fi
        if grep -q "baseline:" "$FAST_LIVO_DIR/config/$config"; then
            echo "    ✓ 包含 baseline 参数"
        fi
    else
        echo "  ✗ 未找到 config/$config"
    fi
done
echo ""

# 3. 检查源代码修复
echo "[3/6] 检查源代码修复..."
if grep -q "CRITICAL: disparityToDepth" "$FAST_LIVO_DIR/src/down_cam_processor.cpp"; then
    echo "  ✓ disparityToDepth 已添加安全检查"
fi
if grep -q "CRITICAL: depthToPointCloud" "$FAST_LIVO_DIR/src/down_cam_processor.cpp"; then
    echo "  ✓ depthToPointCloud 已添加安全检查"
fi
if grep -q "CRITICAL: DownCamProcessor::initialize" "$FAST_LIVO_DIR/src/down_cam_processor.cpp"; then
    echo "  ✓ initialize 已添加参数验证"
fi
echo ""

# 4. 检查 launch 文件
echo "[4/6] 检查 launch 文件..."
if [ -f "$FAST_LIVO_DIR/launch/dual_camera_system.launch" ]; then
    echo "  ✓ 找到 launch 文件"
    if grep -q "down_cam.*yaml" "$FAST_LIVO_DIR/launch/dual_camera_system.launch"; then
        echo "    ✓ launch 文件包含配置加载"
    fi
fi
echo ""

# 5. 检查 ROS 环境
echo "[5/6] 检查 ROS 环境..."
if [ -z "$ROS_MASTER_URI" ]; then
    echo "  ⚠ 未检测到 ROS_MASTER_URI（通常在 roslaunch 时设置）"
    echo "    如需运行节点，请先 source devel/setup.bash 并启动 roscore"
else
    echo "  ✓ ROS_MASTER_URI: $ROS_MASTER_URI"
fi
echo ""

# 6. 建议
echo "[6/6] 建议的测试步骤..."
cat << 'EOF'

1. 源环境：
   source /home/nuaa/AAV_Project/LZP/catkin_ws/devel/setup.bash

2. 启动 ROS master：
   roscore

3. 启动 FAST-LIVO2 映射节点（新终端）：
   roslaunch fast_livo mapping_avia.launch

4. 启动 dual_camera_system 节点（新终端）：
   roslaunch fast_livo dual_camera_system.launch

5. 播放数据包（新终端）：
   rosbag play /path/to/dataset.bag --loop

6. 观察节点输出：
   ✓ 若看到 "Down camera callback stamps" → 节点正常工作
   ✓ 若看到 "Published X points from down camera" → 点云生成成功
   ✓ 若无错误信息 → 修复成功！

7. 可视化（可选，新终端）：
   rviz -d /home/nuaa/AAV_Project/LZP/catkin_ws/src/FAST-LIVO2/rviz_cfg/default.rviz
   - 在 rviz 中订阅 /down_cam/point_cloud 话题
   - 在 rviz 中订阅 /down_cam/disparity_vis 话题查看视差图

问题排查：
- 崩溃：查看 ~/.ros/log/ 中的完整错误日志
- 无点云输出：检查下视图像话题是否在发布（rostopic list）
- 参数错误：查看节点启动时的日志中的参数验证信息

EOF

echo ""
echo "=========================================="
echo "诊断完成！"
echo "=========================================="
