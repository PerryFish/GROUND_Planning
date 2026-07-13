import os

from ament_index_python.packages import get_package_share_directory
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, OpaqueFunction
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node


def _as_bool(value):
    return str(value).lower() in ("1", "true", "yes", "on")


def _launch_setup(context, *_args, **_kwargs):
    publish_cmd_vel = LaunchConfiguration("publish_cmd_vel").perform(context)
    if _as_bool(publish_cmd_vel):
        raise RuntimeError("P1 readonly bridge forbids publish_cmd_vel:=true")

    share = get_package_share_directory("merge_mapping_bringup")
    config_dir = os.path.join(share, "config")
    return [
        Node(
            package="bimodal_map_adapter",
            executable="map3d_adapter_node",
            name="map3d_adapter_node",
            output="screen",
            parameters=[os.path.join(config_dir, "bimodal_map_interface.yaml")],
        ),
        Node(
            package="ground_mapping_bridge",
            executable="ground_tf_bridge_node",
            name="ground_tf_bridge_node",
            output="screen",
            parameters=[os.path.join(config_dir, "ground_mapping_bridge.yaml")],
        ),
        Node(
            package="ground_3d_projection",
            executable="ground_3d_projection_node",
            name="ground_3d_projection_node",
            output="screen",
            parameters=[os.path.join(config_dir, "ground_3d_projection.yaml")],
        ),
        Node(
            package="localization_status_monitor",
            executable="localization_status_monitor_node",
            name="localization_status_monitor_node",
            output="screen",
            parameters=[os.path.join(config_dir, "localization_status_monitor.yaml")],
        ),
    ]


def generate_launch_description():
    return LaunchDescription(
        [
            DeclareLaunchArgument("start_fast_livo", default_value="false"),
            DeclareLaunchArgument("start_nav2", default_value="false"),
            DeclareLaunchArgument("start_explore", default_value="false"),
            DeclareLaunchArgument("start_rviz", default_value="false"),
            DeclareLaunchArgument("readonly_probe", default_value="true"),
            DeclareLaunchArgument("publish_cmd_vel", default_value="false"),
            OpaqueFunction(function=_launch_setup),
        ]
    )
