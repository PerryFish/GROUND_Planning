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


def republish_node(name, in_topic, out_topic):
    return Node(
        condition=IfCondition(LaunchConfiguration("republish")),
        package="image_transport",
        executable="republish",
        name=name,
        arguments=["compressed", "raw"],
        remappings=[
            ("in/compressed", in_topic),
            ("out", out_topic),
        ],
        output="screen",
    )


def generate_launch_description():
    pkg_share = FindPackageShare("fast_livo")

    return LaunchDescription([
        DeclareLaunchArgument("rviz", default_value="false"),
        DeclareLaunchArgument("republish", default_value="false"),
        mapping_node(pkg_share, ['m3dgr_mid360.yaml', 'detect.yaml', 'optimizer.yaml', 'camera_pinhole_m3dgr.yaml']),
        rviz_node(pkg_share, "fast_livo2.rviz"),
        republish_node("image_transport_1", "/camera/color/image_raw/compressed", "/camera/color/image_raw"),
        republish_node("republish", "/left_camera/image/compressed", "/left_camera/image"),
    ])
