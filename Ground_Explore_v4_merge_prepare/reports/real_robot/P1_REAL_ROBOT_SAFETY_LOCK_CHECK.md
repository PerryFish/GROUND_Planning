# P1 Real Robot Safety Lock Check

generated_at=2026-07-05T10:45:48+08:00
root=/home/nuaa/ZHY/Ground_Explore_v4

GROUND_EXPLORE_V4_P1_REAL_ROBOT_SAFETY_LOCK_CHECK
active_control_allowed=NO
missing_confirmations=REAL_ROBOT_ACTIVE_CONTROL_CONFIRMED,HARDWARE_ESTOP_VERIFIED,CMD_VEL_MUX_VERIFIED,DEADMAN_SWITCH_VERIFIED,COLLISION_MONITOR_VERIFIED
safety_lock_result=FAIL_CLOSED
cmd_vel_published=NO

## Required Confirmations

| variable | required_value | current_value |
|---|---|---|
| REAL_ROBOT_ACTIVE_CONTROL_CONFIRMED | YES | UNSET |
| HARDWARE_ESTOP_VERIFIED | YES | UNSET |
| CMD_VEL_MUX_VERIFIED | YES | UNSET |
| DEADMAN_SWITCH_VERIFIED | YES | UNSET |
| COLLISION_MONITOR_VERIFIED | YES | UNSET |

Default behavior is fail-closed. This script never publishes /cmd_vel.
