import os

from ament_index_python.packages import get_package_share_directory
from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, IncludeLaunchDescription, OpaqueFunction
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch.substitutions import LaunchConfiguration
from launch_ros.actions import Node


def _as_bool(value):
    return str(value).lower() in ("1", "true", "yes", "on")


def _setup(context, *_args, **_kwargs):
    if _as_bool(LaunchConfiguration("publish_cmd_vel").perform(context)):
        raise RuntimeError("P5 readonly launch forbids publish_cmd_vel:=true")
    if _as_bool(LaunchConfiguration("start_synthetic_source").perform(context)):
        raise RuntimeError("P5 final validation forbids synthetic source")
    if _as_bool(LaunchConfiguration("start_controller").perform(context)):
        raise RuntimeError("P5 planner-only launch refuses start_controller:=true")
    if _as_bool(LaunchConfiguration("start_bt_navigator").perform(context)):
        raise RuntimeError("P5 planner-only launch refuses start_bt_navigator:=true")

    share = get_package_share_directory("merge_mapping_bringup")
    params = os.path.join(share, "config", "p4_nav2_planner_only_shadow.yaml")
    actions = []
    if _as_bool(LaunchConfiguration("start_adapter").perform(context)):
        actions.append(
            IncludeLaunchDescription(
                PythonLaunchDescriptionSource(os.path.join(share, "launch", "ground_mapping_bridge_readonly.launch.py")),
                launch_arguments={
                    "start_fast_livo": "false",
                    "start_nav2": "false",
                    "start_explore": "false",
                    "start_rviz": "false",
                    "readonly_probe": "true",
                    "publish_cmd_vel": "false",
                }.items(),
            )
        )
    if _as_bool(LaunchConfiguration("start_nav2_planner").perform(context)):
        actions.extend(
            [
                Node(package="nav2_planner", executable="planner_server", name="planner_server", output="screen", parameters=[params]),
                Node(package="nav2_lifecycle_manager", executable="lifecycle_manager", name="lifecycle_manager_planner", output="screen", parameters=[params]),
            ]
        )
    return actions


def generate_launch_description():
    return LaunchDescription(
        [
            DeclareLaunchArgument("source_mode", default_value="external_fast_livo"),
            DeclareLaunchArgument("start_synthetic_source", default_value="false"),
            DeclareLaunchArgument("start_adapter", default_value="true"),
            DeclareLaunchArgument("start_nav2_planner", default_value="true"),
            DeclareLaunchArgument("start_controller", default_value="false"),
            DeclareLaunchArgument("start_bt_navigator", default_value="false"),
            DeclareLaunchArgument("start_explore", default_value="false"),
            DeclareLaunchArgument("start_rviz", default_value="false"),
            DeclareLaunchArgument("publish_cmd_vel", default_value="false"),
            DeclareLaunchArgument("use_sim_time", default_value="false"),
            OpaqueFunction(function=_setup),
        ]
    )

