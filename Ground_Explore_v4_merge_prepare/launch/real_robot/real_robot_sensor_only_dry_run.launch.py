"""P1 real robot sensor-only dry-run launch template.

This launch file intentionally starts no Gazebo, Nav2, SLAM, RViz, explore_lite,
or cmd_vel publisher. Future P2 work should include real sensor/base-state
drivers here while keeping motor output disabled.

Expected future includes:
- real base driver in odom-only or motor-disabled mode
- LiDAR driver publishing LaserScan
- optional IMU driver
- robot_state_publisher with the real URDF/xacro
- static transforms for sensor mounts when not provided by URDF
"""

from launch import LaunchDescription
from launch.actions import LogInfo


def generate_launch_description():
    return LaunchDescription([
        LogInfo(msg=(
            "P1 sensor-only dry-run template: no Gazebo, no Nav2, no SLAM, "
            "no RViz, no explore_lite, no cmd_vel publisher. Add real drivers "
            "in P2 with motor output disabled."
        )),
    ])
