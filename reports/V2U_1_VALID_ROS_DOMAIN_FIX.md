# V2U-1 Valid ROS Domain Fix

- Date: 2026-06-26
- Workspace: /home/nuaa/ZHY/Ground_Explore_v2

## Change

- Default `GROUND_EXPLORE_ROS_DOMAIN_ID` changed to `118`.
- Default `GROUND_EXPLORE_GAZEBO_MASTER_URI` changed to `http://127.0.0.1:11520`.
- Added guard that rejects `ROS_DOMAIN_ID > 232` with the required FastDDS message.
- Explicit exports added for:
  - `ROS_DOMAIN_ID`
  - `ROS_LOCALHOST_ONLY=1`
  - `ROS2CLI_NO_DAEMON=1`
  - `FASTDDS_BUILTIN_TRANSPORTS=UDPv4`
  - `GAZEBO_MASTER_URI`
  - `GAZEBO_IP=127.0.0.1`

## Notes

This avoids the FastDDS port overflow seen with `ROS_DOMAIN_ID=318`.
