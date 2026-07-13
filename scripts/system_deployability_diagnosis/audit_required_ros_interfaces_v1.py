#!/usr/bin/env python3
from pathlib import Path

MERGE_ROOT = Path("/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping")
OUT_ROOT = MERGE_ROOT / "reports/system_deployability_diagnosis"
OUT_FILE = OUT_ROOT / "REQUIRED_ROS_INTERFACES_FOR_REAL_ROBOT_V1.md"


def main() -> int:
    OUT_ROOT.mkdir(parents=True, exist_ok=True)
    text = """# Required ROS Interfaces For Real Robot V1

REQUIRED_ROS_INTERFACES_FOR_REAL_ROBOT_V1
minimum_required_topics=/scan,/odom,/tf,/tf_static,/map,/cmd_vel_nav,/cmd_vel_safe,/cmd_vel
minimum_required_frames=map,odom,base_link,base_footprint,laser,camera_link,imu_link
minimum_required_safety=hardware_estop,software_estop,cmd_vel_mux,deadman,velocity_limiter,collision_monitor
final_status=PASS

## Required Topics

| topic | type | source | requirement |
| --- | --- | --- | --- |
| `/scan` | `sensor_msgs/msg/LaserScan` | LiDAR driver | >=5Hz, recommended >=10Hz, `frame_id=laser` or actual LiDAR frame. |
| `/odom` | `nav_msgs/msg/Odometry` | Base driver or EKF | >=20Hz, `frame_id=odom`, `child_frame_id=base_link` or `base_footprint`. |
| `/tf` | `tf2_msgs/msg/TFMessage` | odom, SLAM, robot_state_publisher | Dynamic `odom -> base_link/base_footprint` and SLAM `map -> odom`. |
| `/tf_static` | `tf2_msgs/msg/TFMessage` | robot_state_publisher/static broadcasters | Static `base_link/base_footprint -> laser`; optional `base_link -> camera_link`, `base_link -> imu_link`. |
| `/map` | `nav_msgs/msg/OccupancyGrid` | SLAM Toolbox | Required for Nav2 global costmap and explore_lite. |
| `/cmd_vel_nav` | `geometry_msgs/msg/Twist` | Nav2 raw output | Must not connect directly to motors. |
| `/cmd_vel_safe` | `geometry_msgs/msg/Twist` | safety chain | Output after mux, deadman, limiter, E-stop, and collision monitor. |
| `/cmd_vel` | `geometry_msgs/msg/Twist` | final base interface | Only allowed if confirmed as safety-chain output to base driver. |

## Optional Topics

| topic | type | purpose |
| --- | --- | --- |
| `/imu` | `sensor_msgs/msg/Imu` | Optional odom/EKF stabilization. |
| `/stereo/left/image_raw` | `sensor_msgs/msg/Image` | Optional stereo recording/perception. |
| `/stereo/right/image_raw` | `sensor_msgs/msg/Image` | Optional stereo recording/perception. |
| `/stereo/left/camera_info` | `sensor_msgs/msg/CameraInfo` | Required if stereo is used. |
| `/stereo/right/camera_info` | `sensor_msgs/msg/CameraInfo` | Required if stereo is used. |
| `/stereo/depth` | depth image | Optional depth perception; validate compute load. |
| `/stereo/points` | `sensor_msgs/msg/PointCloud2` | Optional obstacle/perception input; high compute cost. |

## Required Frames

| frame | role |
| --- | --- |
| `map` | Global SLAM frame. |
| `odom` | Continuous local odometry frame. |
| `base_link` | Robot body frame. |
| `base_footprint` | 2D planar base frame, if used by Nav2. |
| `laser` | LiDAR frame or actual LiDAR frame name. |
| `camera_link` | Optional camera body frame. |
| `imu_link` | Optional IMU frame. |

## Required TF Chain

```text
map -> odom
odom -> base_link or base_footprint
base_link/base_footprint -> laser
base_link -> camera_link optional
base_link -> imu_link optional
```

## Launch/Profile Items That Must Change For Real Robot

| item | required change |
| --- | --- |
| `use_sim_time` | Set `false` for live robot; only use `true` during rosbag replay with `/clock`. |
| `robot_base_frame` | Match real `base_link` or `base_footprint`. |
| `odom_topic` | Match real odom source, usually `/odom`. |
| `scan_topic` | Match real LiDAR topic, usually `/scan`. |
| `footprint` | Use measured polygon or measured robot radius. |
| `robot_radius` | Use only if circular approximation is valid. |
| `max_vel_x` | Start conservatively; first raised-wheel target 0.05 m/s. |
| `max_vel_theta` | Start conservatively and validate turn radius/slip. |
| `inflation_radius` | Set from footprint, uncertainty, and stopping distance. |
| `obstacle_range` | Match real LiDAR useful range. |
| `raytrace_range` | Match real LiDAR clearing range. |
| `costmap plugins` | Use real obstacle source and inflation settings. |
| `cmd_vel output remap` | Nav2 raw output should be `/cmd_vel_nav`; final `/cmd_vel` only after safety chain. |
"""
    OUT_FILE.write_text(text)
    print(OUT_FILE)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
