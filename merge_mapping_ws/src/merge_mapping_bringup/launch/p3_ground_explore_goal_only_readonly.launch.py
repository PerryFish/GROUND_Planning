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
        raise RuntimeError("P3 readonly launch forbids publish_cmd_vel:=true")
    if _as_bool(LaunchConfiguration("start_nav2_full_stack").perform(context)):
        raise RuntimeError("P3A goal-only launch refuses start_nav2_full_stack:=true; use P3B shadow launch")

    share = get_package_share_directory("merge_mapping_bringup")
    config_dir = os.path.join(share, "config")
    actions = []

    if _as_bool(LaunchConfiguration("start_synthetic_source").perform(context)):
        actions.append(
            IncludeLaunchDescription(
                PythonLaunchDescriptionSource(os.path.join(share, "launch", "p2_synthetic_fast_livo_source.launch.py"))
            )
        )

    if _as_bool(LaunchConfiguration("start_adapter").perform(context)):
        actions.append(
            IncludeLaunchDescription(
                PythonLaunchDescriptionSource(os.path.join(share, "launch", "ground_mapping_bridge_readonly.launch.py")),
                launch_arguments={
                    "start_fast_livo": "false",
                    "start_nav2": "false",
                    "start_explore": "false",
                    "start_rviz": LaunchConfiguration("start_rviz"),
                    "readonly_probe": "true",
                    "publish_cmd_vel": "false",
                }.items(),
            )
        )

    if _as_bool(LaunchConfiguration("start_nav2_shadow_server").perform(context)):
        actions.append(
            Node(
                package="p3_nav2_action_shadow",
                executable="navigate_to_pose_shadow_server_node",
                name="navigate_to_pose_shadow_server_node",
                output="screen",
                parameters=[os.path.join(config_dir, "p3_nav2_shadow.yaml")],
            )
        )

    if _as_bool(LaunchConfiguration("start_explore").perform(context)):
        actions.append(
            Node(
                package="explore_lite",
                executable="explore",
                name="explore_node",
                namespace=LaunchConfiguration("explore_namespace"),
                output="screen",
                parameters=[
                    os.path.join(config_dir, "p3_explore_lite_readonly.yaml"),
                    {
                        "use_sim_time": False,
                        "robot_base_frame": LaunchConfiguration("robot_base_frame"),
                        "costmap_topic": LaunchConfiguration("map_topic"),
                        "costmap_updates_topic": "/map_updates",
                    },
                ],
                remappings=[("/tf", "tf"), ("/tf_static", "tf_static")],
            )
        )

    return actions


def generate_launch_description():
    return LaunchDescription(
        [
            DeclareLaunchArgument("source_mode", default_value="synthetic"),
            DeclareLaunchArgument("start_synthetic_source", default_value="true"),
            DeclareLaunchArgument("start_adapter", default_value="true"),
            DeclareLaunchArgument("start_explore", default_value="true"),
            DeclareLaunchArgument("start_nav2_shadow_server", default_value="true"),
            DeclareLaunchArgument("start_nav2_full_stack", default_value="false"),
            DeclareLaunchArgument("start_rviz", default_value="false"),
            DeclareLaunchArgument("publish_cmd_vel", default_value="false"),
            DeclareLaunchArgument("runtime_sec", default_value="45"),
            DeclareLaunchArgument("explore_namespace", default_value=""),
            DeclareLaunchArgument("map_topic", default_value="/map"),
            DeclareLaunchArgument("odom_topic", default_value="/odom"),
            DeclareLaunchArgument("base_frame", default_value="base_link"),
            DeclareLaunchArgument("global_frame", default_value="map"),
            DeclareLaunchArgument("robot_base_frame", default_value="base_link"),
            DeclareLaunchArgument("action_name", default_value="/navigate_to_pose"),
            OpaqueFunction(function=_setup),
        ]
    )
