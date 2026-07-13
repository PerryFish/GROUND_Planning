from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, LogInfo, OpaqueFunction
from launch.substitutions import LaunchConfiguration


def _as_bool(value):
    return str(value).lower() in ("1", "true", "yes", "on")


def _guard(context, *_args, **_kwargs):
    if _as_bool(LaunchConfiguration("publish_cmd_vel").perform(context)):
        raise RuntimeError("P4C shadow launch forbids publish_cmd_vel:=true")
    return [LogInfo(msg="P4C full NavigateToPose shadow launch is staged for follow-up; P4B planner-only is default.")]


def generate_launch_description():
    return LaunchDescription(
        [
            DeclareLaunchArgument("publish_cmd_vel", default_value="false"),
            DeclareLaunchArgument("cmd_vel_remap", default_value="/cmd_vel_nav_shadow"),
            OpaqueFunction(function=_guard),
        ]
    )
