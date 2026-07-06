# P1 TF Requirements

The real robot TF tree must support:

```text
map -> odom -> base_link/base_footprint -> laser
```

Optional IMU TF:

```text
base_link -> imu_link
```

## Required Transforms

| transform | provider | required_when | notes |
|---|---|---|---|
| `map->odom` | SLAM Toolbox or localization | SLAM/Nav2 dry-run and active navigation | Can be absent during pure sensor-only P2 before SLAM |
| `odom->base_link` or `odom->base_footprint` | base driver or `robot_localization` | P2 and later | Must be continuous and low latency |
| `base_link->laser` or `base_footprint->laser` | URDF `robot_state_publisher` or `static_transform_publisher` | P2 and later | Must match LaserScan `frame_id` |
| `base_link->imu_link` | URDF/static TF | optional | Required if IMU is used in EKF |

## Provider Rules

1. `map->odom` can be provided by SLAM Toolbox during unknown-environment mapping or by localization for known maps.
2. `odom->base` should be provided by the base odometry driver or by `robot_localization` if wheel odom and IMU are fused.
3. `base->laser` must be provided by the real robot URDF through `robot_state_publisher` or by an explicit static transform.
4. TF errors will cause SLAM and Nav2 failures, including missing maps, out-of-bounds costmaps, invalid goals, and unsafe planning.

## Validation Requirements

| check | requirement |
|---|---|
| odom to base | Required; either `odom->base_link` or `odom->base_footprint` |
| base to laser | Required; either `base_link->laser` or `base_footprint->laser` |
| map to odom | Optional in P2 sensor-only, required before Nav2 planning |
| max TF age | target <= 0.5 sec for live transforms |
| frame names | Must match topic `frame_id` values |

Use `scripts/real_robot/audit_real_robot_tf_p1.py` after P2 sensor-only bringup.
