import os

from launch import LaunchDescription
from launch_ros.actions import Node


def generate_launch_description():
    urdf_path = "/opt/ros/humble/share/nav2_bringup/urdf/turtlebot3_waffle.urdf"
    with open(urdf_path, "r", encoding="utf-8") as infp:
        robot_description = infp.read()

    return LaunchDescription([
        Node(
            package="robot_state_publisher",
            executable="robot_state_publisher",
            name="robot_state_publisher",
            output="screen",
            parameters=[{
                "use_sim_time": True,
                "robot_description": robot_description,
            }],
            remappings=[
                ("/tf", "tf"),
                ("/tf_static", "tf_static"),
            ],
        )
    ])
