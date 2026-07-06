"""SENSOR ONLY TEMPLATE.
NO CMD_VEL.
NO ACTIVE CONTROL.

This P2 launch template intentionally starts no real driver by default. It must
not start Gazebo, Nav2, explore_lite, or any cmd_vel publisher.

Future P2 includes should be added only after the real hardware interface is
known:
- base driver in read-only, odom-only, motor-disabled, or wheels-lifted mode
- LiDAR driver publishing LaserScan
- optional IMU driver
- robot_state_publisher with the real URDF/xacro
- static TF publishers for sensor mounts if not provided by URDF
"""

from launch import LaunchDescription
from launch.actions import LogInfo


def generate_launch_description():
    return LaunchDescription([
        LogInfo(msg=(
            "P2 sensor-only template: no Gazebo, no Nav2, no explore_lite, "
            "no /cmd_vel publisher, no active control. Add real sensor drivers "
            "only when motor output is disabled."
        )),
    ])
