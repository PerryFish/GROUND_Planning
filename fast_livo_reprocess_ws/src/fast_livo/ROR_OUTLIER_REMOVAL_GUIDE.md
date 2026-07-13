# 点云离群点过滤 - 简洁实现

## 方案说明

使用 **半径离群点移除（ROR - Radius Outlier Removal）** 来过滤运动模糊和遮挡边界产生的零散点。

这是最简单高效的方法：
- **原理**：如果一个点在指定半径内的邻居数少于阈值，就认为是离群点并移除
- **优点**：简单、快速、参数少、效果好
- **缺点**：无法处理太复杂的场景

## 配置参数

在 `config/down_cam1.yaml` 中：

```yaml
down_cam:
  # 点云半径离群点移除（ROR）配置
  ror_radius: 0.15              # 搜索半径 (m)，默认 15cm
  ror_min_neighbors: 5          # 半径内至少要有此数量的邻居
  
  # 体素下采样
  downsample_res: 0.02          # 体素大小 (m)，0表示不下采样
```

## 调节方法

### 处理运动模糊
- **问题**：运动时产生很多拖影点
- **解决**：
  - 减小 `ror_radius`（如 0.1）→ 更激进地移除散点
  - 增大 `ror_min_neighbors`（如 8-10）→ 要求更多邻居

### 处理遮挡边界
- **问题**：远近不一致处产生零散点
- **解决**：
  - 保持默认参数就可以
  - 如果效果不够，再增大 `ror_min_neighbors`

### 参数推荐值

| 场景 | ror_radius | ror_min_neighbors | 说明 |
|------|-----------|------------------|------|
| 静止，点云密集 | 0.2-0.3 | 3-4 | 保守，保留更多细节 |
| 正常运动 | 0.15 | 5 | **推荐默认** |
| 快速运动，模糊严重 | 0.1 | 8-10 | 激进，移除更多散点 |

## 代码调用流程

```
process() 
  → disparityToDepth()    # 视差转深度
  → depthToPointCloud()   # 深度转点云
  → filterPointCloud()    # ← 点云过滤在这里
    ├─ VoxelGrid（体素下采样）← 步骤 1：先下采样
    └─ ROR（半径离群点移除） ← 步骤 2：再移除离群点
```

**为什么先下采样再过滤？**
- 减少 ROR 的计算量
- 点云更均匀，离群点检测更准确
- 避免密集点被误判为离群点

## 工作原理

简单示意：

```
扫描每个点P：
  查询半径 r 内的邻居数
  IF 邻居数 < min_neighbors:
    删除点 P
  ELSE:
    保留点 P
```

**示例**：
- `ror_radius=0.15m`, `ror_min_neighbors=5`
- 点P在15cm内有3个邻居 → 删除（离群点）
- 点Q在15cm内有6个邻居 → 保留（正常点）

## 性能考虑

- **速度**：ROR 使用 KDTree，时间复杂度约 O(n log n)
- **内存**：不会显著增加内存占用
- **实时性**：对点云 < 100k 点实时处理无压力

## 调试建议

1. **首次运行**：使用默认参数
   ```yaml
   ror_radius: 0.15
   ror_min_neighbors: 5
   ```

2. **观察效果**：ROS 日志会打印
   ```
   ROR(r=0.15, n=5) + VoxelGrid(0.02) -> 5832 points
   ```

3. **逐步调整**：
   - 如果有太多散点 → 增大 `ror_min_neighbors`
   - 如果丢失太多点 → 减小 `ror_min_neighbors` 或增大 `ror_radius`

## 对比其他方法

| 方法 | 复杂度 | 效果 | 参数数 |
|------|--------|------|--------|
| 统计离群点（SOR） | 高 | 好 | 多 |
| **半径离群点（ROR）** | **低** | **好** | **2** |
| 深度图离群点 | 中 | 中 | 多 |
| 边缘过滤 | 中 | 一般 | 多 |

## 常见问题

**Q: 点云太稀疏，过滤后更少了？**
- A: 减小 `ror_min_neighbors` 或增大 `ror_radius`

**Q: 点云还有很多噪点？**
- A: 增大 `ror_min_neighbors`

**Q: 整个物体被过滤掉了？**
- A: 参数太激进了，回到默认值重新调整

## 相关代码位置

- **实现**：`src/down_cam_processor.cpp` - `filterPointCloud()` 函数
- **配置**：`config/down_cam1.yaml` - `ror_*` 参数
- **加载**：`src/dual_camera_integration.cpp` - loadConfiguration()
- **结构体**：`include/down_cam_processor.h` - `StereoConfig`
