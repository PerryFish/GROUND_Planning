from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument
from launch.conditions import IfCondition
from launch.substitutions import LaunchConfiguration, PathJoinSubstitution
from launch_ros.actions import Node
from launch_ros.substitutions import FindPackageShare


def config_file(pkg_share, name):
    return PathJoinSubstitution([pkg_share, "config", name])


def rviz_file(pkg_share, name):
    return PathJoinSubstitution([pkg_share, "rviz_cfg", name])


def mapping_node(pkg_share, config_files):
    return Node(
        package="fast_livo",
        executable="fastlivo_mapping",
        name="laserMapping",
        output="screen",
        parameters=[config_file(pkg_share, name) for name in config_files],
        prefix=LaunchConfiguration("prefix"),
    )


def rviz_node(pkg_share, config_name):
    return Node(
        condition=IfCondition(LaunchConfiguration("rviz")),
        package="rviz2",
        executable="rviz2",
        name="rviz",
        arguments=["-d", rviz_file(pkg_share, config_name)],
        output="screen",
    )


def generate_launch_description():
    pkg_share = FindPackageShare("fast_livo")

    return LaunchDescription([
        DeclareLaunchArgument("rviz", default_value="true"),
        DeclareLaunchArgument("prefix", default_value=""),
        mapping_node(pkg_share, [
            "usb.yaml",
            "detect.yaml",
            "optimizer.yaml",
            "camera_pinhole_mid360.yaml",
        ]),
        rviz_node(pkg_share, "fast_livo2.rviz"),
    ])
