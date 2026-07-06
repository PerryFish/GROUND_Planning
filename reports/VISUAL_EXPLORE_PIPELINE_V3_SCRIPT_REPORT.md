# Visual Explore Pipeline V3 Script Report

Generated: 2026-07-01

## V2 Log Evidence

The v2 package logs show that TurtleBot3 did spawn and odom was published:

- `SpawnEntity: Successfully spawned entity [turtlebot3_waffle]`
- `turtlebot3_diff_drive: Advertise odometry on [/odom]`
- `turtlebot3_diff_drive: Publishing odom transforms between [odom] and [base_footprint]`
- `robot_state_publisher` loaded `base_footprint`, `base_link`, `base_scan`, and wheel segments.

So the current issue should not be treated as a total Gazebo factory, spawn, or odom absence.

## Real Blocker

The key blocker is the robot initial pose relative to the map/costmap:

`Robot is out of bounds of the costmap`

and:

`Sensor origin at (-2.06, -0.50) is out of map bounds (0.00, 0.00) to (4.98, 4.98).`

The official launch spawns near `x=-2.0, y=-0.5`, while the initial map/costmap starts around positive coordinates. Nav2 can become active, but planning and costmap raytracing are invalid because the robot begins outside the known map bounds.

## V3 Strategy

V3 no longer uses the official `tb3_simulation_launch.py` as the first choice. It uses split bringup:

1. Gazebo factory starts without RViz.
2. `robot_state_publisher` starts and fixed base TF is verified.
3. TurtleBot3 is spawned at the center-safe default pose `x=1.0, y=1.0, z=0.01, yaw=0.0`.
4. SLAM starts only after scan, odom, joint states, and odom/base TF are present.
5. Nav2 starts only after `/map`, `map -> odom`, and `map -> base_footprint` are stable.
6. RViz starts separately after core readiness, so an RViz crash does not take down core bringup.
7. Manual goal runs before explore_lite.
8. explore_lite runs only after manual goal proves planning, cmd_vel, and odom motion.

The spawn pose can be overridden with:

- `GROUND_EXPLORE_ROBOT_X`
- `GROUND_EXPLORE_ROBOT_Y`
- `GROUND_EXPLORE_ROBOT_YAW`

## User Command

Run only:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_visual_explore_pipeline_v3.sh
```

After it finishes, first send:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/VISUAL_EXPLORE_PIPELINE_V3_FINAL_SUMMARY.md`

If that is not enough, upload:

`/home/nuaa/ZHY/Ground_Explore_v4/latest_visual_explore_pipeline_v3_package.tar.gz`
