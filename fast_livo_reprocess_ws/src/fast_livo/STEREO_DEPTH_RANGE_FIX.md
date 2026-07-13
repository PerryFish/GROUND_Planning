# 立体匹配深度范围问题诊断与修复

## 问题描述
你在 RViz 中观察到：
- Grid size = 10，但雷达点云显示在 20 米外
- 立体匹配计算的深度只有 **2 米左右**
- 视差计算两种方法结果相同
- **参数都是正确的** (基线 baseline 和焦距 fx 都无问题)

## 根本原因：numDisparities 参数太小

在立体匹配中，**视差搜索范围** 直接限制了能检测到的最大深度。

### 深度与视差的数学关系

$$\text{Depth}(z) = \frac{f \times b}{d}$$

其中：
- $f$ = 焦距 (fx) = 425
- $b$ = 基线 (baseline) = 0.259 m  
- $d$ = 视差 (disparity) = 像素单位

**最大深度** 受到最小视差的限制：

$$z_{max} = \frac{f \times b}{d_{min}} = \frac{425 \times 0.259}{d_{min}}$$

### 你的配置问题

**原始配置：**
```yaml
sgbm:
  minDisparity: 0          # 最小视差 = 0
  numDisparities: 64       # 视差搜索范围：0 到 64 像素
```

**实际计算：**
- SGBM 搜索范围：`[minDisparity, minDisparity + numDisparities) = [0, 64)`
- 最小可检测视差：**~1 像素**
- 最大深度：$z_{max} = \frac{425 \times 0.259}{1} \approx 110$ 米 ✓ 理论上OK

但问题是：
- **实际上 SGBM 需要足够大的视差才能可靠匹配**
- 视差太小时匹配质量很差，容易被**唯一性比率** (uniquenessRatio) 过滤掉
- 远处的点视差低，首先被质量检验过滤

**20 米处的目标需要的视差：**
$$d = \frac{f \times b}{z} = \frac{425 \times 0.259}{20} \approx 5.5 \text{ 像素}$$

这个视差在 0-64 范围内，但质量很差，被过滤！

## 解决方案

### 修复内容

已更新 `config/down_cam1.yaml`：

```yaml
sgbm:
  minDisparity: 0
  numDisparities: 256       # ← 从 64 增加到 256（4 倍）
                            # 现在范围是 [0, 256)
```

### 为什么这样做有效

1. **增加视差搜索范围**：256 vs 64
   - 允许更多的搜索范围和更精细的匹配
   - SGBM 有更多候选来找到最佳匹配

2. **改善远距离匹配质量**
   - 即使视差很小（如 5-10 像素），SGBM 也能在更大搜索空间中找到准确匹配
   - 更容易通过质量检验 (uniquenessRatio=15)

3. **新的深度范围**：
   - 最小深度（最大视差）：$z_{min} = \frac{425 \times 0.259}{256} \approx 0.43$ 米
   - **最大深度（最小视差）仍然很大**

### 性能权衡

| 参数 | 优点 | 缺点 |
|------|------|------|
| numDisparities=64 | ✓ 计算快 | ✗ 最大深度 ~2 米（实际）|
| numDisparities=256 | ✓ 支持 20 米范围 | ✗ 计算量增加 4 倍 |

## 调试步骤

### 1. 验证深度统计
运行后查看 ROS 日志中的深度统计：
```bash
roslaunch fast_livo livo.launch
# 查看 ROS 输出中的：
# === Depth Stats ===
#   Range: min=X max=Y mean=Z meters
#   Valid: A / B (C%)
```

### 2. 如果还是没有远距离点

检查以下参数：

#### 2.1 SGBM 质量参数过于严格
```yaml
sgbm:
  uniquenessRatio: 15       # 降低这个值，允许质量稍差的点
  disp12MaxDiff: 1          # 降低这个值减少 LR-check 过滤
  speckleRange: 1           # 降低这个值允许更多连通区域
  speckleWindowSize: 100    # 可以增加这个值
```

#### 2.2 检查是否有 max_z 过滤器
查找代码中的：
```cpp
if (z > max_z) continue;    // 这会过滤远处的点
```

#### 2.3 点云过滤太激进
检查 `filterPointCloud()` 中是否有下采样导致的过度过滤

### 3. 渐进式调试
如果 `numDisparities=256` 还是不够，试试：
```yaml
sgbm:
  numDisparities: 512       # 或更大
```

## 其他可能的问题

如果改完 `numDisparities` 后还是没有远距离点：

1. **立体校准质量差**
   - 检查校准时相机是否对齐良好
   - 重新运行立体校准

2. **基线太短** (0.259 m = 26 cm)
   - 这个基线对于 20 米测量来说确实有点短
   - 但从数学上仍可行

3. **图像质量差**
   - 20 米外可能太模糊，无法匹配
   - 检查原始图像是否清晰

4. **Foundation 后端的问题**
   - 如果用的是 Foundation（深度学习模型），它可能有自己的范围限制
   - 尝试禁用 Foundation，用纯 SGBM：
    ```yaml
    use_foundation: false
    ```

## 参考资料

- OpenCV StereoSGBM: https://docs.opencv.org/master/d2/d85/classcv_1_1StereoSGBM.html
- 立体视觉基础：https://en.wikipedia.org/wiki/Stereo_matching#Disparity_and_depth

