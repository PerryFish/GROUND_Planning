from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.substitutions import LaunchConfiguration, PathJoinSubstitution
from launch_ros.actions import Node
from launch_ros.substitutions import FindPackageShare


def generate_launch_description():
    config_file = LaunchConfiguration("config_file")

    return LaunchDescription([
        DeclareLaunchArgument(
            "config_file",
            default_value=PathJoinSubstitution([
                FindPackageShare("fast_livo"),
                "config",
                "down_camera.yaml",
            ]),
        ),
        Node(
            package="fast_livo",
            executable="dual_camera_system",
            name="dual_camera_system",
            output="screen",
            parameters=[config_file],
            remappings=[
                ("down_cam/left", "/down_cam/left"),
                ("down_cam/right", "/down_cam/right"),
            ],
        ),
    ])
