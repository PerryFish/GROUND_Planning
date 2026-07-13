"""DO_NOT_USE_FOR_ACTIVE_CONTROL.

P1 real robot Nav2 dry-run launch template.

This file is a placeholder for future planning validation with use_sim_time=false
and cmd_vel output remapped away from the physical base. It intentionally starts
no Nav2 process in P1 and publishes no /cmd_vel.
"""

from launch import LaunchDescription
from launch.actions import LogInfo


def generate_launch_description():
    return LaunchDescription([
        LogInfo(msg=(
            "P1 Nav2 dry-run template only: use_sim_time=false, no active "
            "control, no /cmd_vel publish. Future P4 should remap Nav2 output "
            "to /cmd_vel_nav2_dry_run before any base connection."
        )),
    ])
