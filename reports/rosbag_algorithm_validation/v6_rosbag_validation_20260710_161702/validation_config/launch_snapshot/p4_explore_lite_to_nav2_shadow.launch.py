from launch import LaunchDescription
from launch.actions import DeclareLaunchArgument, LogInfo, OpaqueFunction
from launch.substitutions import LaunchConfiguration


def _as_bool(value):
    return str(value).lower() in ("1", "true", "yes", "on")


def _guard(context, *_args, **_kwargs):
    if _as_bool(LaunchConfiguration("publish_cmd_vel").perform(context)):
        raise RuntimeError("P4D explore-to-Nav2 shadow launch forbids publish_cmd_vel:=true")
    return [LogInfo(msg="P4D optional explore_lite-to-Nav2 shadow integration is not auto-run in P4B.")]


def generate_launch_description():
    return LaunchDescription(
        [
            DeclareLaunchArgument("publish_cmd_vel", default_value="false"),
            OpaqueFunction(function=_guard),
        ]
    )
