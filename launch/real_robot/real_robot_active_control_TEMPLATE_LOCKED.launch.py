"""ACTIVE CONTROL TEMPLATE ONLY. DO NOT RUN UNTIL SAFETY CHAIN VERIFIED.

This template is locked by default. It must not be used for P1 or P2. It refuses
to generate a launch description unless every required safety confirmation is
provided through environment variables.
"""

import os

from launch import LaunchDescription
from launch.actions import LogInfo


REQUIRED_ENV = [
    "REAL_ROBOT_ACTIVE_CONTROL_CONFIRMED",
    "HARDWARE_ESTOP_VERIFIED",
    "CMD_VEL_MUX_VERIFIED",
    "DEADMAN_SWITCH_VERIFIED",
    "COLLISION_MONITOR_VERIFIED",
]


def generate_launch_description():
    missing = [name for name in REQUIRED_ENV if os.environ.get(name) != "YES"]
    if missing:
        raise RuntimeError(
            "Real robot active control is locked. Missing YES confirmations: "
            + ",".join(missing)
        )
    return LaunchDescription([
        LogInfo(msg=(
            "Safety lock passed, but this P1 file is still a template. Add "
            "real active-control nodes only after P5 validation planning."
        )),
    ])
