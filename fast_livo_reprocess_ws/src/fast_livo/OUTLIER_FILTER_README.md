# 前视相机点云离群点过滤使用说明

## 问题分析

根据你的日志，前视相机生成的点云出现以下问题：
```
X range: [0.621, 7.633] m          # X范围太大，有远处离群点
Y range: [-3.133, 8.291] m         # Y范围也很宽
Z range: [-1.003, 0.618] m         # Z范围正常
```

**根本原因：**
1. **视差匹配错误** - 纹理少或重复纹理区域视差计算失败
2. **空洞填充失误** - 用无效邻域值填充了空洞
3. **缺少离群点过滤** - 没有检测和去除不合理的深度值

---

## 解决方案

我在代码中添加了两层过滤机制：

### 1. **离群点过滤** (Outlier Filtering)
基于邻域一致性检测离群点：
- 计算像素邻域的深度均值和标准差
- 如果像素深度偏离邻域均值超过 N倍标准差，则标记为离群点
- **优点**：能有效检测孤立的错误深度值

### 2. **边缘过滤** (Edge Filtering)  
去除深度不连续的像素：
- 检查像素与相邻像素的深度差异
- 如果差异超过阈值（0.2m），标记为深度边界点
- **优点**：避免保留不稳定的深度边界区域

---

## 使用步骤

### 步骤1：修改配置文件

编辑你的相机配置文件（如 `config/camera_front.yaml` 或 `config/camera_pinhole.yaml`）：

```yaml
down_cam:
  # ... 其他参数 ...
  
  # 深度范围过滤
  min_z: 0.1
  max_z: 4.0                    # 对于前视相机，建议限制在4-5米
  
  # 离群点过滤（新增）
  enable_outlier_filter: true
  outlier_depth_std: 0.4        # 0.4比0.5更严格，过滤更多离群点
  outlier_window_size: 6        # 使用6x6像素窗口检查邻域
  
  # 边缘过滤（新增）
  enable_edge_filter: true      # 启用边缘过滤
```

### 步骤2：参数调整指南

#### 如果还有远处离群点：
```yaml
outlier_depth_std: 0.3         # 从 0.5 减小到 0.3（更严格）
outlier_window_size: 7         # 从 5 增加到 7（检查更大邻域）
max_z: 3.5                      # 进一步限制最大深度
```

#### 如果过滤过度（丢失有效点）：
```yaml
outlier_depth_std: 0.6         # 从 0.5 增加到 0.6（更宽松）
outlier_window_size: 5         # 恢复默认窗口大小
enable_edge_filter: false      # 暂时禁用边缘过滤
```

#### 对于纹理丰富的场景：
```yaml
outlier_depth_std: 0.3
outlier_window_size: 5
enable_edge_filter: true       # 保持启用
max_z: 5.0
```

---

## 编译和运行

### 编译
```bash
cd /home/nuaa/AAV_Project/LZP/catkin_ws
catkin_make -j4
```

### 运行并观察日志
```bash
roslaunch FAST-LIVO2 ... your_launch_file ...
```

查看过滤效果的日志输出：
```
filterDepthOutliers: removed XXX outlier pixels (X.XX%)
filterDepthEdges: removed YYY edge pixels (Y.YY%)
=== Point Cloud Stats (after filtering) ===
  X range: [0.621, 3.5] m        # X范围应该缩小
  Y range: [-1.5, 2.0] m         # Y范围也应该缩小
```

---

## 参数含义详解

| 参数 | 范围 | 默认值 | 说明 |
|-----|------|--------|------|
| `outlier_depth_std` | 0.1-1.0 | 0.5 | 离群点判定阈值。值越小过滤越严格。单位：米。本质是"偏离邻域均值多少倍的标准差才算离群"，推荐0.3-0.5|
| `outlier_window_size` | 3-7 | 5 | 邻域检查窗口大小。值越大检查的邻域越大。单位：像素。推荐3-7 |
| `enable_outlier_filter` | true/false | true | 是否启用离群点过滤 |
| `enable_edge_filter` | true/false | true | 是否启用边缘过滤 |
| `max_z` | 0.5-10 | 5.0 | 最大深度限制。根据相机视野确定，前视相机通常3-5米 |

---

## 原理图解

### 离群点检测原理
```
邻域深度值: [2.0, 1.9, 2.1, 1.95, 2.05, ...]
邻域均值: 2.0 m
邻域标准差: 0.08 m

中心像素深度: 7.0 m
偏离量: |7.0 - 2.0| = 5.0 m
判定: 5.0 > 0.5 * 0.08 ? YES → 标记为离群点
```

### 边缘过滤原理
```
邻域:
    1.5 m
    1.5 m  2.0 m  1.5 m
    1.5 m

中心像素: 3.5 m
最大差异: |3.5 - 1.5| = 2.0 m > 0.2 m 
判定: 是深度边界 → 标记为无效
```

---

## 常见问题

**Q: 为什么我的点云还是有离群点？**
A: 需要调整参数。建议按以下顺序尝试：
1. 减小 `max_z` 到 3-4 米
2. 减小 `outlier_depth_std` 到 0.3
3. 增加 `outlier_window_size` 到 6-7
4. 确保 `enable_outlier_filter: true` 和 `enable_edge_filter: true`

**Q: 点云变得太稀疏了？**
A: 过滤过度。尝试：
1. 增大 `outlier_depth_std` 到 0.6-0.8
2. 禁用 `enable_edge_filter: false`
3. 检查 `max_z` 是否设置过小

**Q: 性能下降了？**
A: 离群点过滤会增加计算量。如需要实时性能：
1. 减小 `outlier_window_size` 到 3
2. 禁用 `enable_edge_filter`
3. 增加降采样 `downsample_res` 到 0.1

**Q: 如何只保留中心视野内的点？**
A: 结合 `max_z` 参数限制。例如：
```yaml
max_z: 3.0           # 限制深度
enable_edge_filter: true  # 去除边界噪点
```

---

## 下一步优化

如果上述方法仍不理想，可尝试：

1. **改进视差匹配**
   - 调整 SGBM 参数（`numDisparities`, `blockSize`）
   - 启用 WLS 滤波（`use_wls: true`）

2. **改进空洞填充**
   - 减少 `hole_fill_iterations`
   - 或禁用空洞填充，依赖过滤

3. **添加置信度图**
   - 使用匹配置信度进行加权过滤
   - 仅保留高置信度的像素

具体配置见 `config/outlier_filter_guide.yaml`
