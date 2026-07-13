from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, IncludeLaunchDescription, LogInfo, OpaqueFunction
from launch.launch_description_sources import PythonLaunchDescriptionSource
from launch.substitutions import LaunchConfiguration, PathJoinSubstitution
from launch_ros.substitutions import FindPackageShare


def _as_bool(value):
    return str(value).lower() in ("1", "true", "yes", "on")


def _guard(context, *_args, **_kwargs):
    if _as_bool(LaunchConfiguration("publish_cmd_vel").perform(context)):
        raise RuntimeError("P1 integrated readonly launch forbids publish_cmd_vel:=true")
    actions = []
    if _as_bool(LaunchConfiguration("start_explore").perform(context)):
        actions.append(
            LogInfo(
                msg=(
                    "start_explore:=true requested, but P1 launch does not start real base control. "
                    "Use a separate safety-reviewed Nav2/explore launch in P2."
                )
            )
        )
    return actions


def generate_launch_description():
    bridge_launch = PathJoinSubstitution(
        [FindPackageShare("merge_mapping_bringup"), "launch", "ground_mapping_bridge_readonly.launch.py"]
    )
    return LaunchDescription(
        [
            DeclareLaunchArgument("start_fast_livo", default_value="false"),
            DeclareLaunchArgument("start_nav2", default_value="false"),
            DeclareLaunchArgument("start_explore", default_value="false"),
            DeclareLaunchArgument("start_rviz", default_value="false"),
            DeclareLaunchArgument("readonly_probe", default_value="true"),
            DeclareLaunchArgument("publish_cmd_vel", default_value="false"),
            OpaqueFunction(function=_guard),
            IncludeLaunchDescription(
                PythonLaunchDescriptionSource(bridge_launch),
                launch_arguments={
                    "start_fast_livo": LaunchConfiguration("start_fast_livo"),
                    "start_nav2": LaunchConfiguration("start_nav2"),
                    "start_explore": LaunchConfiguration("start_explore"),
                    "start_rviz": LaunchConfiguration("start_rviz"),
                    "readonly_probe": LaunchConfiguration("readonly_probe"),
                    "publish_cmd_vel": LaunchConfiguration("publish_cmd_vel"),
                }.items(),
            ),
        ]
    )
