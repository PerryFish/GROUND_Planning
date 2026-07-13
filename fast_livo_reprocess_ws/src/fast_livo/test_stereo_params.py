#!/usr/bin/env python3
"""
快速测试不同 SGBM 参数对深度范围的影响
Test different SGBM parameters' effect on depth range
"""

import cv2
import numpy as np

def test_disparity_depth_calc():
    """测试视差和深度的关系"""
    print("=" * 60)
    print("立体匹配参数诊断")
    print("=" * 60)
    
    # 你的相机参数
    fx = 425.0
    baseline = 0.259
    
    print(f"\n相机参数：")
    print(f"  fx (焦距) = {fx}")
    print(f"  baseline (基线) = {baseline}")
    
    print(f"\n深度与视差的关系：z = (fx * baseline) / d")
    print(f"  其中 d = 视差（像素）")
    
    # 计算不同视差对应的深度
    print(f"\n视差 -> 深度 转换表：")
    print(f"  {'视差(px)':<12} {'深度(m)':<12}")
    print("-" * 24)
    
    for d in [0.5, 1, 2, 3, 5, 10, 20, 50, 100, 200]:
        if d > 0:
            z = (fx * baseline) / d
            print(f"  {d:<12.1f} {z:<12.2f}")
    
    # 对于 20 米的目标，需要多少视差？
    target_z = 20  # 20 米
    required_disp = (fx * baseline) / target_z
    print(f"\n目标深度 {target_z}m 需要的视差：{required_disp:.2f} 像素")
    
    # SGBM 参数对视差范围的影响
    print("\n" + "=" * 60)
    print("不同 SGBM 参数配置的视差范围分析")
    print("=" * 60)
    
    configs = [
        {"name": "原始配置", "minDisp": 0, "numDisp": 64},
        {"name": "我修改的", "minDisp": 0, "numDisp": 192},
        {"name": "推荐配置", "minDisp": 0, "numDisp": 256},
        {"name": "激进配置", "minDisp": 0, "numDisp": 512},
    ]
    
    print(f"\n{'配置':<15} {'视差范围':<20} {'最小视差':<12} {'理论最大深度':<15}")
    print("-" * 62)
    
    for cfg in configs:
        minD = cfg["minDisp"]
        numD = cfg["numDisp"]
        max_range = f"[{minD}, {minD+numD})"
        min_disp = max(0.1, minD)  # 避免 0
        max_depth = (fx * baseline) / min_disp if min_disp > 0 else float('inf')
        
        print(f"{cfg['name']:<15} {max_range:<20} {min_disp:<12.1f} {max_depth:<15.2f}")
    
    print("\n提示：理论最大深度只是下限，实际还受到：")
    print("  1. uniquenessRatio - 视差质量检验")
    print("  2. speckleRange - 连通性过滤")
    print("  3. blockSize - 越大对远距离越有利")
    print("  4. WLS 平滑 - 可能过滤掉异常点")
    
    print("\n" + "=" * 60)
    print("当前问题分析：")
    print("=" * 60)
    print(f"✓ 你看到的 2m 深度限制来自：")
    print(f"  - Foundation 模型可能不支持远距离")
    print(f"  - 或 SGBM 的质量检验过滤了小视差的点")
    print(f"\n✓ 修复方向：")
    print(f"  1. 禁用 Foundation (use_foundation: false)")
    print(f"  2. 增大 blockSize (7->11)")
    print(f"  3. 降低 uniquenessRatio (15->10)")
    print(f"  4. 放宽 speckle 参数")
    print(f"  5. 禁用 WLS 平滑")
    print("=" * 60)

if __name__ == "__main__":
    test_disparity_depth_calc()
