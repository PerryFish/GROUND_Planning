#!/usr/bin/env python3
# -*- coding: utf-8 -*-
import rospy
import numpy as np
import pandas as pd
from geometry_msgs.msg import PoseStamped
from scipy.spatial.transform import Rotation

def quat_rotate_vector(quat, vec):
    """
    四元数旋转向量 xyzw 顺序
    """
    rot = Rotation.from_quat(quat[:, :4])
    return rot.apply(vec)

def read_gt_tum(file_path):
    """
    读取TUM格式真值
    返回：时间戳, 位置[x,y,z], 四元数[x,y,z,w]
    """
    data = pd.read_csv(file_path, sep=' ', header=None).values
    timestamps = data[:, 0]
    positions = data[:, 1:4]
    quats = data[:, 4:8]
    return timestamps, positions, quats

def publish_ground_truth():
    rospy.init_node('ground_truth_publisher', anonymous=True)
    pub = rospy.Publisher('gt', PoseStamped, queue_size=10)

    # ===================== 你的文件路径（改这里）=====================
    gt_file = "/home/nuaa/AAV_Project/LZP/catkin_ws/src/FAST-LIVO2/Log/result/NTU_VIRAL/eee_01_gt.txt"  # 你的真值文件
    # ===============================================================

    # 固定不变的外参（和你转换脚本一致）
    trans_B2prism = np.array([-0.293656, -0.012288, -0.273095])

    # 读取真值
    timestamps, gt_positions, gt_quats = read_gt_tum(gt_file)
    rospy.loginfo(f"读取真值完成，共 {len(timestamps)} 帧")

    # ===================== 【关键】反向坐标变换 =====================
    # 真值 prism 坐标 → SLAM 坐标系
    vecs = np.repeat(trans_B2prism.reshape(1, 3), len(gt_quats), axis=0)
    slam_positions = gt_positions - Rotation.from_quat(gt_quats).apply(vecs)
    # ===============================================================

    rate = rospy.Rate(10)
    for i in range(len(timestamps)):
        if rospy.is_shutdown():
            break

        t = timestamps[i]
        x, y, z = slam_positions[i]
        qx, qy, qz, qw = gt_quats[i]

        # 构造ROS消息
        msg = PoseStamped()
        msg.header.stamp = rospy.Time.now()
        msg.header.frame_id = "camera_init"
        msg.pose.position.x = x
        msg.pose.position.y = y
        msg.pose.position.z = z
        msg.pose.orientation.x = qx
        msg.pose.orientation.y = qy
        msg.pose.orientation.z = qz
        msg.pose.orientation.w = qw

        pub.publish(msg)
        rate.sleep()

    rospy.loginfo("✅ 真值轨迹发布完成（已对齐SLAM坐标系）")

if __name__ == '__main__':
    try:
        publish_ground_truth()
    except rospy.ROSInterruptException:
        pass

