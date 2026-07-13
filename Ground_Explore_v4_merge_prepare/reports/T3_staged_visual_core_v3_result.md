# T3 Staged Visual Core v3 Result

Generated: 2026-06-30

staged_visual_core_v3=FAIL
failed_stage=A

## Result

The staged visual core script was executed:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_staged_visual_core_v3.sh
```

It stopped at Stage A. The summary reported:

- `stage_A_gazebo_factory_gui=FAIL`
- `gzserver_alive=FAIL`
- `gzclient_alive=FAIL`
- `gazebo_node=FAIL`
- `spawn_entity_service=FAIL`

## Stage A Log Evidence

The Stage A log includes:

```text
getifaddres: Operation not permitted
Unable to get local interface addresses
```

This is an execution-shell limitation. The script preserves the real GUI environment and should be run from the host Ubuntu GUI terminal for the authoritative result.

## Required Checks

是否真正 spawn 了 TurtleBot3=NO
是否出现 /scan=NO
是否出现 /odom=NO
是否出现 odom -> base_footprint=NO
是否出现 map -> odom=NO
Nav2 是否 active=NO
/navigate_to_pose 是否存在=NO
RViz 是否应该能看到 RobotModel=NO
下一步是否允许启动 RViz=NO

root_cause=Stage A did not expose Gazebo ROS factory service, so TurtleBot3 cannot be spawned and Nav2/RViz must not start yet.
