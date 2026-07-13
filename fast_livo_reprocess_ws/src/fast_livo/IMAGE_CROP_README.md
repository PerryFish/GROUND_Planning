# 图像边缘去除功能说明

## 功能概述

该功能用于在生成点云前对下视相机的图像进行边缘裁切，以消除图像边缘的畸变问题。边缘的光学畸变会导致生成的点云在图像四周发生扭曲，通过只使用图像中心的有效区域，可以显著改善点云质量。

## 工作原理

1. **图像裁切**：在点云生成前，定义一个感兴趣区域（ROI），只对 ROI 内的像素进行深度图转点云的处理
2. **无损处理**：仅在点云生成阶段应用边缘去除，不修改原始图像和深度图数据
3. **参数化控制**：通过配置文件灵活控制裁切宽度，可根据不同相机和场景调整

## 配置说明

### 配置文件位置
`config/avia.yaml` 中的 `down_camera` 部分

### 配置参数

```yaml
down_camera:
  # 图像边缘去除配置
  enable_image_crop: false          # 是否启用图像边缘去除
  crop_border: 50                   # 边缘裁切宽度（像素）
```

| 参数名 | 类型 | 默认值 | 说明 |
|-------|------|--------|------|
| `enable_image_crop` | bool | `false` | 是否启用图像边缘去除功能 |
| `crop_border` | int | `0` | 边缘裁切宽度（像素）<br>- 0：不裁切<br>- >0：四周各裁切指定宽度 |

### 示例配置

#### 示例 1：禁用边缘去除（默认）
```yaml
down_camera:
  enable_image_crop: false
  crop_border: 0
```

#### 示例 2：启用边缘去除，裁切宽度 50 像素
```yaml
down_camera:
  enable_image_crop: true
  crop_border: 50
```
对于 640×480 的图像，实际使用区域为 540×380 像素（中心区域）

#### 示例 3：启用边缘去除，裁切宽度 30 像素（保守方案）
```yaml
down_camera:
  enable_image_crop: true
  crop_border: 30
```

## 使用建议

### 参数选择

1. **根据图像分辨率选择**
   - 小分辨率（480p）：建议 20-40 像素
   - 中分辨率（720p）：建议 40-60 像素
   - 大分辨率（1080p）：建议 60-100 像素

2. **根据畸变程度选择**
   - 轻微畸变：20-30 像素
   - 中等畸变：30-50 像素
   - 严重畸变：50-80 像素

3. **保留足够的数据**
   - 确保裁切后仍有足够的像素用于点云生成
   - 不建议超过图像宽/高的 30%

### 调试步骤

1. **启用功能**
   ```yaml
   down_camera:
     enable_image_crop: true
     crop_border: 30
   ```

2. **运行系统并观察**
   - 查看生成的点云形状是否改善
   - 检查点云中心区域的密度

3. **调整参数**
   - 若边缘扭曲仍存在：增加 `crop_border` 值
   - 若点云密度下降过多：减少 `crop_border` 值
   - 寻找最佳平衡点

4. **验证效果**
   - 在 RViz 中观看点云可视化
   - 比较启用前后的点云质量

## 技术细节

### 受影响的函数

函数 `depthToPointCloud()` 和 `depthToPointCloudCamera()` 在循环前获取 ROI 信息：

```cpp
// 获取边缘去除后的ROI区域
cv::Rect roi = getImageCropROI(depth.rows, depth.cols);

// 仅遍历 ROI 内的像素
for (int v = roi.y; v < roi.y + roi.height; v++) {
    for (int u = roi.x; u < roi.x + roi.width; u++) {
        // 点云生成逻辑
    }
}
```

### ROI 计算方法

```cpp
cv::Rect DownCamProcessor::getImageCropROI(int height, int width) const {
    if (!stereo_cfg_.enable_image_crop || stereo_cfg_.crop_border <= 0) {
        return cv::Rect(0, 0, width, height);  // 返回全图
    }
    
    int crop = stereo_cfg_.crop_border;
    int x = max(0, crop);                      // 左上角 x
    int y = max(0, crop);                      // 左上角 y
    int w = max(1, width - 2 * crop);          // 宽度
    int h = max(1, height - 2 * crop);         // 高度
    
    return cv::Rect(x, y, w, h);
}
```

## 性能影响

- **点云点数**：减少约 20-40%（取决于 `crop_border` 值）
- **计算时间**：减少约 20-40%（数据量减少）
- **内存使用**：相应减少

## 常见问题

### Q1：启用后点云变少了很多，是这样吗？
**A**：是的，这是正常的。边缘去除会减少约 20-40% 的点云数量，但生成的点云质量会更好，无歪斜。

### Q2：如何判断 `crop_border` 设置是否合适？
**A**：观察点云中心区域的质量，应该没有明显的扭曲或畸变。若还有边缘畸变，增加值；若影响中心数据，减少值。

### Q3：可以动态改变 `crop_border` 值吗？
**A**：需要修改配置文件后重启程序。如需动态调整，可提交 Pull Request 添加 ROS 参数服务器的动态重配置支持。

### Q4：这会影响视觉里程计的精度吗？
**A**：不会有负面影响。去除边缘畸变的点实际上会提高特征匹配的精度。

## 相关代码文件

- **头文件**：`include/down_cam_processor.h`
  - `StereoConfig` 结构体：新增 `enable_image_crop` 和 `crop_border` 字段
  - `getImageCropROI()` 方法：计算 ROI 区域

- **源文件**：`src/down_cam_processor.cpp`
  - `initialize()` 函数：从参数服务器加载配置
  - `depthToPointCloud()` 函数：应用 ROI 裁切
  - `depthToPointCloudCamera()` 函数：应用 ROI 裁切
  - `getImageCropROI()` 实现：计算裁切后的 ROI

## 更新日志

### v1.0 (2026-04-25)
- 初始版本
- 支持可配置的边缘裁切
- 自动从配置文件加载参数
