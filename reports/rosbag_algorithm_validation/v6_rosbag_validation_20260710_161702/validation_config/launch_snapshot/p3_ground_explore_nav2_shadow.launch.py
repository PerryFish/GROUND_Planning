from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, LogInfo, OpaqueFunction
from launch.substitutions import LaunchConfiguration


def _as_bool(value):
    return str(value).lower() in ("1", "true", "yes", "on")


def _guard(context, *_args, **_kwargs):
    if _as_bool(LaunchConfiguration("publish_cmd_vel").perform(context)):
        raise RuntimeError("P3B Nav2 shadow launch forbids publish_cmd_vel:=true")
    return [
        LogInfo(
            msg=(
                "P3B Nav2 full-stack shadow validation is intentionally not auto-started in P3A. "
                "Use P4 for full Nav2 shadow planning with /cmd_vel remapped to /cmd_vel_nav_shadow."
            )
        )
    ]


def generate_launch_description():
    return LaunchDescription(
        [
            DeclareLaunchArgument("start_nav2_full_stack", default_value="false"),
            DeclareLaunchArgument("cmd_vel_remap", default_value="/cmd_vel_nav_shadow"),
            DeclareLaunchArgument("publish_cmd_vel", default_value="false"),
            DeclareLaunchArgument("use_sim_time", default_value="false"),
            DeclareLaunchArgument("autostart", default_value="true"),
            DeclareLaunchArgument("map_topic", default_value="/map"),
            DeclareLaunchArgument("odom_topic", default_value="/odom"),
            DeclareLaunchArgument("base_frame", default_value="base_link"),
            DeclareLaunchArgument("global_frame", default_value="map"),
            OpaqueFunction(function=_guard),
        ]
    )
