# 崩溃问题修复说明

## 问题分析

你在 `down_cam1.yaml` 中添加的新参数导致程序崩溃（exit code -11 = Segmentation Fault）

**根本原因：**
1. 新参数 (`enable_outlier_filter`, `outlier_depth_std`, `outlier_window_size`, `enable_edge_filter`) 在 YAML 中定义了
2. 但在 `dual_camera_integration.cpp` 的 `loadConfiguration()` 函数中**没有加载这些参数**
3. 当过滤函数使用这些参数时，它们保持未初始化状态
4. 特别是 `outlier_window_size` (int) 在未初始化状态下值不确定，可能导致数组越界访问

## 修复内容

### 1. 参数加载修复
在 `dual_camera_integration.cpp` 中添加了参数加载代码（第420-429行）：

```cpp
// Load outlier filtering parameters (NEW)
nh_.param<bool>("down_cam/enable_outlier_filter", stereo_config_.enable_outlier_filter, true);
nh_.param<float>("down_cam/outlier_depth_std", stereo_config_.outlier_depth_std, 0.5f);
nh_.param<int>("down_cam/outlier_window_size", stereo_config_.outlier_window_size, 5);
nh_.param<bool>("down_cam/enable_edge_filter", stereo_config_.enable_edge_filter, true);
```

### 2. 边界检查修复
在 `down_cam_processor.cpp` 的 `filterDepthOutliers()` 函数中添加了安全的边界检查：

```cpp
int kernel_size = stereo_cfg_.outlier_window_size;
// Clamp kernel_size to reasonable range to prevent crashes
if (kernel_size < 1) kernel_size = 1;
if (kernel_size > 10) kernel_size = 10;
```

同时改进了邻域像素访问，添加了边界检查：

```cpp
int ny = y + dy;
int nx = x + dx;
if (ny >= 0 && ny < rows && nx >= 0 && nx < cols) {
    // 安全地访问像素
}
```

## 使用方法

现在你可以正常使用 `down_cam1.yaml` 中的新参数。配置示例：

```yaml
down_cam:
  # ... 其他参数 ...
  
  # 离群点过滤
  enable_outlier_filter: true
  outlier_depth_std: 0.5          # 推荐 0.3-0.8
  outlier_window_size: 5          # 推荐 3-7
  
  # 边缘过滤
  enable_edge_filter: true
```

## 参数说明

| 参数 | 类型 | 默认值 | 说明 |
|------|------|--------|------|
| `enable_outlier_filter` | bool | true | 启用离群点过滤 |
| `outlier_depth_std` | float | 0.5 | 离群点判定阈值（米）。值越小越严格 |
| `outlier_window_size` | int | 5 | 邻域窗口大小（像素）。现在被限制在1-10范围 |
| `enable_edge_filter` | bool | true | 启用边缘过滤，去除深度边界噪点 |

## 重新编译

已经自动重新编译。检查编译结果：

```bash
cd /home/nuaa/AAV_Project/LZP/catkin_ws
catkin_make -j4
```

## 测试

现在可以正常运行 dual_camera_system：

```bash
roslaunch your_package your_launch_file.launch
```

程序不再崩溃，同时会输出过滤效果的日志：

```
filterDepthOutliers: removed XXX outlier pixels (X.XX%)
filterDepthEdges: removed YYY edge pixels (Y.YY%)
```

## 常见问题

**Q: 还是崩溃了？**
A: 检查 YAML 文件中参数名称是否正确：
   - `enable_outlier_filter` (不是 `enableOutlierFilter`)
   - 参数应该在 `down_cam:` 下面
   - 检查参数缩进是否正确

**Q: 参数没有被读取？**
A: 确保你使用的是编译后的新版本。如果不确定，运行：
   ```bash
   catkin_make clean
   catkin_make -j4
   ```

**Q: 过滤效果不明显？**
A: 调整参数：
   - 减小 `outlier_depth_std` 到 0.3-0.4 更严格
   - 增加 `outlier_window_size` 到 6-7 检查更大邻域
