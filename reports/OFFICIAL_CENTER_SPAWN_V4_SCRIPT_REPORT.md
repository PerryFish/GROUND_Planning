# Official Center Spawn V4 Script Report

Generated: 2026-07-01

## Why V3 Split Is No Longer First Choice

The latest v3 run opened Gazebo but did not spawn TurtleBot3. Its summary showed `center_spawn_core_v3=FAIL`, with `/scan`, `/odom`, base TF, map TF, Nav2 lifecycle, and NavigateToPose all failing. That means there is no robot state to plan from, so manual goal and explore_lite must remain gated off.

## Why V4 Uses The Official Launch Logic

The v2 official launch logs prove that the official bringup path can spawn TurtleBot3 and start the diff drive plugin:

- `SpawnEntity: Successfully spawned entity [turtlebot3_waffle]`
- `turtlebot3_diff_drive: Advertise odometry on [/odom]`
- `turtlebot3_diff_drive: Publishing odom transforms between [odom] and [base_footprint]`

The actual v2 blocker was not Gazebo factory or odom absence. It was:

`Robot is out of bounds of the costmap`

and:

`Sensor origin at (-2.06, -0.50) is out of map bounds (0.00, 0.00) to (4.98, 4.98).`

The official default spawn pose `x=-2.00, y=-0.50` starts outside the initial positive map/costmap area.

## V4 Strategy

V4 creates a project-local copy of the official launch:

`/home/nuaa/ZHY/Ground_Explore_v4/launch/tb3_simulation_center_spawn_v4.launch.py`

It does not modify `/opt/ros/humble`. It keeps the official Gazebo, robot_state_publisher, spawn_entity, SLAM, Nav2, params, autostart, composition, namespace, and robot SDF structure, but patches the spawn defaults:

- `robot_x=1.0`
- `robot_y=1.0`
- `robot_z=0.01`
- `robot_yaw=0.0`

RViz is separated from the core launch with `use_rviz=False` by default. The one-click v4 script starts RViz only after core readiness.

## Gates

The v4 pipeline does not treat an open Gazebo window as success. Core readiness requires spawn log success, `/robot_description`, `/joint_states`, `/scan`, `/odom`, `odom -> base_footprint`, `base_footprint -> base_link`, `/map`, `map -> base_footprint`, active Nav2 lifecycle, NavigateToPose action, and no costmap out-of-bounds warning.

Manual goal runs only after core readiness. explore_lite runs only after manual goal passes.

## User Command

Run only:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_official_center_spawn_visual_explore_v4.sh
```

After it finishes, first send:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/OFFICIAL_CENTER_SPAWN_V4_FINAL_SUMMARY.md`

If that is not enough, upload:

`/home/nuaa/ZHY/Ground_Explore_v4/latest_official_center_spawn_v4_package.tar.gz`
