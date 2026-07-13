#!/usr/bin/env python3
"""
完整的深度/视差过滤限制分析报告
Comprehensive analysis of depth/disparity filtering limits
"""

print("""
================================================================================
                  【深度过滤限制分析】 (3 处关键限制)
================================================================================

根据代码 src/down_cam_processor.cpp 中的过滤逻辑，发现 3 个过滤点：

""")

# 显示发现的限制
filters = [
    {
        "name": "过滤点 1: disparityToDepth()",
        "line": 131,
        "code": "if (d <= 1e-3f) { depth = 0.0f; }",
        "desc": "视差小于 0.001 像素被设置为无效",
        "impact": "理论上视差可以很小，但太小会被丢弃"
    },
    {
        "name": "过滤点 2: depthToPointCloud()",
        "line": 208,
        "code": "if (z <= stereo_cfg_.min_z || z >= stereo_cfg_.max_z) continue;",
        "desc": "深度在 [min_z, max_z] 范围外被过滤",
        "impact": "★ 这是最致命的限制！"
    },
    {
        "name": "过滤点 3: generateMapPoints()",
        "line": 607,
        "code": "if (z <= stereo_cfg_.min_z || z >= stereo_cfg_.max_z) continue;",
        "desc": "相同的深度范围检查",
        "impact": "map points 也被同样过滤"
    }
]

for i, f in enumerate(filters, 1):
    print(f"{i}. {f['name']}")
    print(f"   文件行号: {f['line']}")
    print(f"   代码: {f['code']}")
    print(f"   说明: {f['desc']}")
    print(f"   影响: {f['impact']}")
    print()

print("=" * 80)
print("★ 关键发现：最重要的限制是 min_z 和 max_z")
print("=" * 80)

# 查询当前配置的 min_z, max_z
import yaml

try:
    with open('/home/nuaa/AAV_Project/LZP/catkin_ws/src/FAST-LIVO2/config/down_cam1.yaml', 'r') as f:
        cfg = yaml.safe_load(f)
    
    min_z = cfg.get('down_cam', {}).get('min_z', 0.1)
    max_z = cfg.get('down_cam', {}).get('max_z', 5.0)
    
    print(f"\n【当前配置】")
    print(f"  min_z = {min_z} m")
    print(f"  max_z = {max_z} m")
    print(f"  ✓ 深度必须在 [{min_z}, {max_z}] 范围内，否则被丢弃")
    
except Exception as e:
    print(f"\n  [读取失败] {e}")

print(f"""

【代码逻辑】
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

下面是具体的过滤代码（以 depthToPointCloud() 为例）：

```cpp
// 第 208 行
if (z <= stereo_cfg_.min_z || z >= stereo_cfg_.max_z) continue;
//  ↑ 深度 <= 最小值         ↑ 深度 >= 最大值
//    被丢弃                   被丢弃
```

这意味着：
  ✓ z = 0.1m → 被丢弃 (因为 z <= min_z 0.1)
  ✓ z = 0.09m → 被丢弃
  ✓ z = 5.0m → 被丢弃 (因为 z >= max_z 5.0)
  ✓ z = 5.1m → 被丢弃
  ✓ z = 20m → 被丢弃 ❌

  ✗ z = 0.5m → 保留
  ✗ z = 2.5m → 保留
  ✗ z = 4.99m → 保留


【为什么改大 baseline 会导致无效输出？】
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

当你把 baseline 放大 10 倍：
  baseline_old = 0.259 m
  baseline_new = 2.59 m

同一个视差对应的深度会变：
  z = (fx * baseline) / d

例如对于视差 d = 100px：
  z_old = (425 * 0.259) / 100 = 1.1 m
  z_new = (425 * 2.59) / 100 = 11.0 m ❌ 超过 max_z = 5.0!

结果：所有计算出来的深度都超过 max_z，全部被 continue 跳过！
     → 点云为空
     → "无效"输出


【解决方案】
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

1️⃣  查看并修改配置文件中的 max_z:

    配置文件: config/down_cam1.yaml
    
    修改前:
      down_cam:
        min_z: 0.1
        max_z: 5.0
    
    需要的改动:
      down_cam:
        min_z: 0.1
        max_z: 100.0  # 或更大的值，根据实际需求


2️⃣  在代码中也检查默认值:

    文件: include/down_cam_processor.h 第 34-35 行
    
    struct StereoConfig {
      float min_z = 0.1f;
      float max_z = 5.0f;  ← 这是硬编码的默认值
    }
    
    这里的默认值会被 YAML 配置覆盖，但值得检查


3️⃣  在 dual_camera_integration.cpp 中也有加载:

    文件: src/dual_camera_integration.cpp 第 416-417 行
    
    nh_.param<float>("down_cam/min_z", stereo_config_.min_z, 0.1f);
    nh_.param<float>("down_cam/max_z", stereo_config_.max_z, 5.0f);
    
    默认值仍然是 5.0f


【完整的过滤链】
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

视差图 → disparityToDepth() → 深度图
          ↓
          过滤 1: if (d <= 1e-3f) depth = 0
          ↓
        深度图 → depthToPointCloud()
                 ↓
                 过滤 2: if (z <= min_z || z >= max_z) continue
                 ↓
               点云输出

还有其他过滤：
  • ground_filter: if (p_body.z() < ground_filter) continue;
  • image_crop: 边缘裁切


【建议的调试步骤】
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

✓ 第 1 步：确认你改的参数
  检查你修改时的设置，是否同时改了配置文件和基线值

✓ 第 2 步：计算理论深度范围
  当你改大 baseline 10 倍时，计算新的深度范围会是多少
  看是否超出了 max_z

✓ 第 3 步：临时增大 max_z 做测试
  改为一个很大的值（如 1000.0）
  运行，看是否能输出点云

✓ 第 4 步：ROS 日志查看
  检查"Depth Stats"中的 min/max 深度
  看是否都被过滤掉了


【总结】
━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━

你的发现是正确的：
  ✓ 代码确实有深度范围过滤
  ✓ max_z = 5.0 是硬限制
  ✓ 改大 baseline 导致所有深度超过这个限制
  ✓ 所以输出无效

解决办法：
  → 增大 config/down_cam1.yaml 中的 max_z 参数
  → 或改小 baseline 的倍增系数
  → 或在调试时临时禁用这个过滤（但不建议用于生产环境）

================================================================================
""")
