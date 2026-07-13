import os

from ament_index_python.packages import get_package_share_directory
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, ExecuteProcess, IncludeLaunchDescription, OpaqueFunction
from launch.conditions import IfCondition
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node


def _as_bool(value):
    return str(value).lower() in ("1", "true", "yes", "on")


def _setup(context, *_args, **_kwargs):
    if _as_bool(LaunchConfiguration("publish_cmd_vel").perform(context)):
        raise RuntimeError("P2 runtime validation forbids publish_cmd_vel:=true")

    source_mode = LaunchConfiguration("source_mode").perform(context)
    start_adapter = _as_bool(LaunchConfiguration("start_adapter").perform(context))
    start_synthetic = _as_bool(LaunchConfiguration("start_synthetic_source").perform(context))
    start_bag = _as_bool(LaunchConfiguration("start_bag_replay").perform(context))
    bag_path = LaunchConfiguration("bag_path").perform(context)
    actions = []

    share = get_package_share_directory("merge_mapping_bringup")
    if start_synthetic and source_mode == "synthetic":
        actions.append(
            IncludeLaunchDescription(
                PythonLaunchDescriptionSource(os.path.join(share, "launch", "p2_synthetic_fast_livo_source.launch.py"))
            )
        )

    if start_bag and source_mode == "bag":
        if not bag_path:
            raise RuntimeError("source_mode:=bag requires bag_path")
        actions.append(ExecuteProcess(cmd=["ros2", "bag", "play", bag_path, "--clock"], output="screen"))

    if start_adapter:
        actions.extend(
            [
                IncludeLaunchDescription(
                    PythonLaunchDescriptionSource(os.path.join(share, "launch", "ground_mapping_bridge_readonly.launch.py")),
                    launch_arguments={
                        "start_fast_livo": LaunchConfiguration("start_fast_livo"),
                        "start_nav2": LaunchConfiguration("start_nav2"),
                        "start_explore": LaunchConfiguration("start_explore"),
                        "start_rviz": LaunchConfiguration("start_rviz"),
                        "readonly_probe": "true",
                        "publish_cmd_vel": "false",
                    }.items(),
                )
            ]
        )

    return actions


def generate_launch_description():
    return LaunchDescription(
        [
            DeclareLaunchArgument("source_mode", default_value="synthetic"),
            DeclareLaunchArgument("bag_path", default_value=""),
            DeclareLaunchArgument("start_adapter", default_value="true"),
            DeclareLaunchArgument("start_fast_livo", default_value="false"),
            DeclareLaunchArgument("start_bag_replay", default_value="false"),
            DeclareLaunchArgument("start_synthetic_source", default_value="true"),
            DeclareLaunchArgument("start_nav2", default_value="false"),
            DeclareLaunchArgument("start_explore", default_value="false"),
            DeclareLaunchArgument("start_rviz", default_value="false"),
            DeclareLaunchArgument("publish_cmd_vel", default_value="false"),
            DeclareLaunchArgument("runtime_sec", default_value="20"),
            OpaqueFunction(function=_setup),
        ]
    )
