import re
import matplotlib.pyplot as plt
from collections import defaultdict

# 解析日志文件
def parse_log(filename):
    lap_values = defaultdict(int)  # 拉普拉斯方差计数
    visual_status = []             # [OK] or [DEGRADED]
    tracked_points, degraded_count = 0, 0

    with open(filename, 'r') as file:
        for line in file:
            if "[VIO]" in line and "lap_var=" in line:
                # 提取 lap_var 和 DEGRADED/OK 状态
                lap_match = re.search(r'lap_var=([\d\.]+)', line)
                status_match = re.search(r'-> (\w+)', line)
                if lap_match and status_match:
                    lap_value = float(lap_match.group(1))
                    status = status_match.group(1)
                    lap_values[lap_value] += 1
                    visual_status.append(status)
                    if status == "DEGRADED":
                        degraded_count += 1
    return lap_values, visual_status, degraded_count


# 绘制统计图，观察分布规律
def plot_lap_var(lap_values):
    lap_keys = sorted(lap_values.keys())  # 拉普拉斯方差范围
    lap_count = [lap_values[lap] for lap in lap_keys]

    # 绘制统计曲线
    plt.figure(figsize=(12, 8))
    plt.plot(lap_keys, lap_count, label="Laplace Variance Frequency")
    plt.axvline(x=55, color='red', linestyle='--', label="Threshold: 55")
    plt.axvline(x=60, color='green', linestyle='--', label="Threshold: 60")
    plt.xlabel("Laplacian Variance (lap_var)")
    plt.ylabel("Frequency")
    plt.title("Laplacian Variance vs. Degradation Frequency")
    plt.legend()
    plt.grid()
    plt.show()


# 使用提取结果进行分析
lap_values, visual_status, degraded_count = parse_log('lap55.log')  # 替换为实际日志文件路径
print(f"Degraded Frequency: {degraded_count}/{len(visual_status)} Total Entries")
plot_lap_var(lap_values)
