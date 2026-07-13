#!/usr/bin/env python3
# ~/fastlivo_dbg/scripts/parse_diag.py
import rosbag, pandas as pd, re, os, sys

bag_file = sys.argv[1]   # diag_xxxx.bag
csv_base = os.path.splitext(bag_file)[0]

# 1. 导出关键 topic 到 csv（比 rostopic echo 快）
bag = rosbag.Bag(bag_file)
topics = ['/aft_mapped_to_init', '/cloud_effected', '/visual_sub_map']
for t in topics:
    data = []
    for _, msg, _ in bag.read_messages(t):
        if 'pose' in msg.__slots__:        # odometry
            p = msg.pose.pose.position
            data.append([msg.header.stamp.to_sec(), p.x, p.y, p.z])
        else:                              # PointCloud2
            data.append([msg.header.stamp.to_sec(), msg.width])
    pd.DataFrame(data).to_csv(f'{csv_base}_{t.replace("/", "")}.csv', index=False)
bag.close()

# 2. 解析终端日志（假设通过 2>&1 录成 txt）
log_file = bag_file.replace('.bag', '.txt')
if not os.path.exists(log_file):
    print("请将运行日志重定向到", log_file); exit(1)

lio, vio, plane, imu = [], [], [], []
with open(log_file) as f:
    for line in f:
        if m := re.search(r'\[L3_LIO\] eff=(\d+) res=([\d\.]+)', line):
            lio.append([float(line.split()[0]), int(m.group(1)), float(m.group(2))])
        if m := re.search(r'\[L3_VIO\] retrieve=(\d+) new=(\d+)', line):
            vio.append([float(line.split()[0]), int(m.group(1)), int(m.group(2))])
        if m := re.search(r'\[L3_PLANE\] ptpl=(\d+)', line):
            plane.append([float(line.split()[0]), int(m.group(1))])
        if m := re.search(r'\[L3_IMU\] g_norm=([\d\.]+)', line):
            imu.append([float(line.split()[0]), float(m.group(1))])

pd.DataFrame(lio,  columns=['t', 'eff', 'res']).to_csv(f'{csv_base}_lio.csv', index=False)
pd.DataFrame(vio,  columns=['t', 'retrieve', 'new']).to_csv(f'{csv_base}_vio.csv', index=False)
pd.DataFrame(plane,columns=['t', 'ptpl']).to_csv(f'{csv_base}_plane.csv', index=False)
pd.DataFrame(imu,  columns=['t', 'g_norm']).to_csv(f'{csv_base}_imu.csv', index=False)

# 3. 自动判漂移 + 原因提示
df = pd.read_csv(f'{csv_base}_lio.csv')
drift_idx = df[(df.eff < 100) & (df.res > 0.03)].index
if len(drift_idx) == 0:
    print("✅ 未检测到明显漂移")
else:
    first = drift_idx[0]
    t0 = df.iloc[first].t
    print(f"⚠️  漂移起始帧 ≈ {first}  (time={t0:.3f})")
    print("→ 可能原因对照：")
    print("  激光有效点 < 100 且残差 > 0.03  →  ①盲区间隙大 ②原始点稀")
    if pd.read_csv(f'{csv_base}_vio.csv').iloc[first].retrieve < 10:
        print("  视觉retrieve=0                →  ①外参错 ②时间戳偏移 ③图像过黑/曝光")
    if pd.read_csv(f'{csv_base}_imu.csv').iloc[first].g_norm < 9.5 or pd.read_csv(f'{csv_base}_imu.csv').iloc[first].g_norm > 9.9:
        print("  IMU重力范数≠9.8              →  ①数据集单位错 ②重力对齐关")
