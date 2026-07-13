# Jetson Nano Humble Deployment Overview

Stage: `GROUND_EXPLORE_V4_JETSON_NANO_HUMBLE_REAL_ROBOT_DEPLOYMENT_PREP_V1`

Root: `/home/nuaa/ZHY/Ground_Explore_v4`

Stable baseline: `stable V8.18 / Ctrl+C RViz shutdown-safe simulation baseline`

## Current Assumption

The user has confirmed that the Jetson Nano already has ROS2 Humble. Native Humble availability is therefore not treated as the main blocker in this audit. The remaining deployment risk is concentrated in Jetson Nano system compatibility, performance, sensor drivers, base driver behavior, DDS networking, TF, odom, and the real robot command safety chain.

## What V8.18 Is

V8.18 is still a Gazebo simulation baseline. It is not a direct real robot active-control release.

Recommended simulation command:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
```

Simulation emergency stop command:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/emergency_stop_ground_v8_18.sh
```

## Reusable Ideas And Modules

| item | reuse status | notes |
| --- | --- | --- |
| SLAM Toolbox structure | reusable after real sensor validation | Real `/scan`, `/tf`, `/odom`, and `use_sim_time=false` are required. |
| Nav2 planning framework | reusable after real robot parameter tuning | Footprint, speed, acceleration, inflation, controller, and recovery behavior must be re-tuned. |
| explore_lite logic | reusable after safety gate | Exploration must publish through a safe command chain, not directly to motors. |
| watchdog concept | reusable | Real robot watchdog must stop motors, not only clean simulation processes. |
| RViz configuration | partially reusable | RViz should usually run on a host PC, not on Jetson Nano for long sessions. |
| return home state machine idea | reusable after field validation | Return path must be tested at low speed in a known area. |
| logs and evidence package mechanism | reusable | Keep logs lightweight on Nano storage. |
| Ctrl+C / shutdown-safe mechanism | reusable as an idea | Real robot shutdown must also command motor stop through hardware/base safety. |

## Not Directly Reusable From Simulation

| simulation item | real robot replacement |
| --- | --- |
| Gazebo launch | Real sensor/base bringup launch. |
| TurtleBot3 spawn | Real URDF and robot_state_publisher. |
| Simulated `/scan` | Real LiDAR driver topic. |
| Simulated `/odom` | Base driver odom or `robot_localization`. |
| Simulated robot_state_publisher assumptions | Real URDF, xacro, and calibrated static transforms. |
| Simulation emergency stop | Hardware estop, software estop, deadman, mux, collision monitor, and base-driver timeout. |
| `use_sim_time=true` | Must be `false` on the real robot unless replaying bags. |
| TurtleBot3 dimensions, speed, footprint | Must be replaced by measured robot geometry and conservative limits. |

## Real Robot Work Required Before Active Control

- Base driver for the real motor controller.
- LiDAR driver with stable ROS2 Humble `/scan`.
- Stereo camera driver and calibration if the stereo camera is used.
- Real URDF and TF tree.
- Stable `/odom` from encoders and optionally IMU fusion.
- Safe command chain from Nav2 to base driver.
- Nav2 parameters tuned to real footprint, speed, acceleration, costmap, and controller behavior.
- SLAM parameters tuned to real LiDAR frequency, range, and mounting.
- Low-speed validation.
- Hardware and software emergency stop validation.

## Recommended Minimum Deployment Route

1. Jetson Nano runs sensor drivers and base driver.
2. If Jetson Nano performance is enough, move SLAM/Nav2/explore onto Nano.
3. If Jetson Nano performance is not enough, Jetson publishes sensors/base topics and an Ubuntu 22.04 host runs SLAM, Nav2, explore_lite, and RViz.

First stage recommendation: use Jetson Nano as the sensor/base interface and run heavy planning/RViz on the host PC until performance and DDS behavior are measured.

