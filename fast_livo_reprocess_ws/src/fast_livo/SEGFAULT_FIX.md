# dual_camera_system 段错误（SIGSEGV -11）修复说明

## 问题描述
`dual_camera_system` 节点启动后立即崩溃，退出码 -11（SIGSEGV - 段错误），原因是在处理深度数据和点云生成时，访问了未正确初始化的内存。

## 根本原因分析

### 1. **配置文件参数路径错误**（关键）
**文件**: `config/down_cam.yaml`

**问题**:
- 配置中将参数放在 `down_cam/filter/` 子节点中（如 `filter/min_z`）
- 但代码在 `dual_camera_integration.cpp` 的 `loadConfiguration()` 中读取的是 `down_cam/min_z`
- 导致参数读取失败，使用默认值

**代码位置**:
```cpp
// 配置中是这样：
// filter:
//   min_z: 0.0
//   max_z: 150.0

// 但代码读的是这样：
nh_.param<float>("down_cam/min_z", stereo_config_.min_z, 0.1f);  // 使用默认值 0.1
nh_.param<float>("down_cam/max_z", stereo_config_.max_z, 5.0f);  // 使用默认值 5.0
```

### 2. **关键相机参数未初始化**（关键）
**问题**: 
- 当 `cam_l_` 为 nullptr 时（vikit 相机加载失败或未加载），代码会使用针孔模型的参数 `fx/fy/cx/cy`
- 这些参数的默认值为 0，导致在计算点云时进行除零操作或非法内存访问

**受影响函数**:
- `disparityToDepth()`: 计算 `depth = (fx * baseline) / disparity` 时，若 `fx=0` 则崩溃
- `depthToPointCloud()`: 计算 `x = (u - cx) * z / fx` 时，若 `fx=0` 则崩溃

### 3. **缺少安全检查**（重要）
- `disparityToDepth()` 函数没有验证 `fx` 和 `baseline` 是否有效
- `depthToPointCloud()` 函数没有验证 `fx/fy` 是否非零（当 `cam_l_==nullptr` 时）
- `initialize()` 函数没有验证参数有效性

## 修复方案

### 修复 1：更正配置文件参数路径
**文件**: `config/down_cam.yaml`

```yaml
# 改为顶层参数（不在 filter 子节点中）
down_cam:
  # ... 相机模型参数 ...
  
  # 点云过滤与下采样参数（从 filter 子节点移到顶层）
  min_z: 0.0        # 最小深度 (m)
  max_z: 150.0      # 最大深度 (m)
  ground_filter: -1 # ground_filter < 0 表示禁用
  downsample_res: 0.0
  
  # 添加默认相机参数以防止 vikit 加载失败
  fx: 425.0         # 左目焦距
  fy: 427.0         # 左目焦距
  cx: 386.0         # 左目主点
  cy: 242.0         # 左目主点
  baseline: 0.259   # 基线长度
```

### 修复 2：在 disparityToDepth() 中添加安全检查
**文件**: `src/down_cam_processor.cpp`

```cpp
void DownCamProcessor::disparityToDepth(const Mat& disp, Mat& depth) {
    depth.create(disp.size(), CV_32F);
    
    // SAFETY CHECK: Validate camera parameters
    if (stereo_cfg_.fx <= 1e-6 || stereo_cfg_.baseline <= 1e-6) {
        ROS_ERROR("CRITICAL: disparityToDepth failed - invalid camera params: fx=%.6f baseline=%.6f", 
                  stereo_cfg_.fx, stereo_cfg_.baseline);
        depth = Mat::zeros(disp.size(), CV_32F);
        return;
    }
    
    // ... 正常计算 ...
}
```

### 修复 3：在 depthToPointCloud() 中添加安全检查
**文件**: `src/down_cam_processor.cpp`

```cpp
void DownCamProcessor::depthToPointCloud(const Mat& depth,
                                        const Mat& left_img,
                                        const StatesGroup& state,
                                        PointCloudXYZI::Ptr& cloud) {
    if (!cloud) return;
    cloud->clear();

    // SAFETY CHECK: Validate camera parameters if cam_l_ is nullptr
    if (cam_l_ == nullptr && (stereo_cfg_.fx <= 1e-6 || stereo_cfg_.fy <= 1e-6)) {
        ROS_ERROR("CRITICAL: depthToPointCloud failed - no vikit camera model AND invalid intrinsics: fx=%.6f fy=%.6f", 
                  stereo_cfg_.fx, stereo_cfg_.fy);
        return;
    }
    
    // ... 正常处理 ...
}
```

### 修复 4：在 initialize() 中验证参数
**文件**: `src/down_cam_processor.cpp`

```cpp
bool DownCamProcessor::initialize(const string& config_file,
                                  const StereoConfig& stereo_cfg,
                                  const SGBMConfig& sgbm_cfg,
                                  vk::AbstractCamera* cam_l,
                                  vk::AbstractCamera* cam_r) {
    stereo_cfg_ = stereo_cfg;
    sgbm_cfg_ = sgbm_cfg;
    cam_l_ = cam_l;
    cam_r_ = cam_r;

    // CRITICAL VALIDATION: Check camera parameters
    if (cam_l_ == nullptr && (stereo_cfg_.fx <= 1e-6 || stereo_cfg_.fy <= 1e-6)) {
        ROS_ERROR("CRITICAL: DownCamProcessor::initialize - No vikit camera model and invalid intrinsics!");
        ROS_ERROR("  cam_l_=%p, fx=%.6f, fy=%.6f, baseline=%.6f",
                  cam_l_, stereo_cfg_.fx, stereo_cfg_.fy, stereo_cfg_.baseline);
        return false;  // 初始化失败，防止后续崩溃
    }
    if (stereo_cfg_.baseline <= 1e-6) {
        ROS_ERROR("CRITICAL: DownCamProcessor::initialize - Invalid baseline: %.6f", stereo_cfg_.baseline);
        return false;
    }

    ROS_INFO("DownCamProcessor::initialize - Camera params: fx=%.2f fy=%.2f cx=%.2f cy=%.2f baseline=%.6f",
             stereo_cfg_.fx, stereo_cfg_.fy, stereo_cfg_.cx, stereo_cfg_.cy, stereo_cfg_.baseline);
    
    // ... 继续初始化 ...
    return true;
}
```

## 测试步骤

### 1. **重新编译**
```bash
cd /home/nuaa/AAV_Project/LZP/catkin_ws
catkin_make -j4
```

### 2. **启动节点（带调试输出）**
```bash
# 终端1：启动 FAST-LIVO2 原始映射节点
roslaunch fast_livo mapping_avia.launch

# 终端2：启动 dual_camera_system（启用 DEBUG 日志）
export ROSCONSOLE_CONFIG_FILE=$HOME/.ros/rosconsole_debug.conf
roslaunch fast_livo dual_camera_system.launch
```

### 3. **播放数据包**
```bash
# 终端3：播放包含下视相机图像的 ROS bag
rosbag play /path/to/your/dataset.bag
```

### 4. **验证输出**
观察 dual_camera_system 节点的输出信息：
- ✅ 成功：看到 "Down camera callback stamps" 和点云统计信息
- ✅ 成功：没有崩溃，节点持续运行
- ❌ 失败：仍然看到段错误或参数验证错误

### 5. **可视化点云**
```bash
rviz -d /home/nuaa/AAV_Project/LZP/catkin_ws/src/FAST-LIVO2/rviz_cfg/default.rviz
# 在 rviz 中订阅 /down_cam/point_cloud 话题
```

## 变更说明

| 文件 | 修改 | 目的 |
|------|------|------|
| `config/down_cam.yaml` | 移动参数位置，添加默认相机参数 | 确保参数正确加载 |
| `src/down_cam_processor.cpp` | 添加参数验证和安全检查 | 防止除零和空指针访问 |

## 故障排除

### 问题：仍然崩溃，但错误信息不同
- 检查 ROS 日志文件：`~/.ros/log/*/dual_camera_system*.log`
- 查看详细错误信息以确定是否解决了这个特定问题

### 问题：点云为空
- 检查 vikit 相机模型是否正确加载：看日志中 "Failed to load vikit camera model"
- 检查下视图像话题是否有发布：`rostopic list | grep down_cam`
- 检查 SGBM 视差是否计算成功：观察 "Disparity Stats" 日志

### 问题：参数读取仍然失败
- 确保 launch 文件正确加载了配置文件：
  ```xml
  <rosparam file="$(find fast_livo)/config/down_cam.yaml" command="load" />
  ```

## 相关文件
- Launch 文件: `launch/dual_camera_system.launch`
- 配置文件: `config/down_cam.yaml`, `config/down_cam1.yaml`
- 源代码: `src/dual_camera_integration.cpp`, `src/down_cam_processor.cpp`
- 头文件: `include/down_cam_processor.h`

## 编译验证
```
✓ 编译无误：dual_camera_system 和 down_cam_disparity_test 都成功编译
✓ 没有编译警告（与修复相关的）
✓ 链接成功
```

---
**修复日期**: 2026-04-25  
**修复版本**: 1.0  
**测试环境**: ROS Melodic/Noetic, Ubuntu 18.04/20.04, OpenCV 4.x  
