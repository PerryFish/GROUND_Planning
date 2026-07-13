"""V3 reference launch.

The production v3 pipeline uses scripts/host_run_center_spawn_core_v3.sh so
Nav2 can be delayed until scan, odom, and map TF are stable. This launch file
exists as a documented local entry point for the center spawn pose defaults.
"""

from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument


def generate_launch_description():
    return LaunchDescription([
        DeclareLaunchArgument("robot_x", default_value="1.0"),
        DeclareLaunchArgument("robot_y", default_value="1.0"),
        DeclareLaunchArgument("robot_z", default_value="0.01"),
        DeclareLaunchArgument("robot_yaw", default_value="0.0"),
    ])
