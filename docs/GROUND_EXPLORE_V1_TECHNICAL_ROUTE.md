# Ground Explore V1 Technical Route

## System Layers

Ground Explore V1 is a simulation-only autonomous exploration stack for a ground robot. The stack is split into five layers:

1. Gazebo Classic simulates the TurtleBot3 Waffle robot, laser scan, odometry, TF, and differential drive response.
2. SLAM Toolbox consumes `/scan`, `/odom`, and `/tf` to publish the online occupancy grid `/map`.
3. m-explore-ros2 consumes the current map and searches for frontier regions between known free space and unknown space.
4. Nav2 receives frontier goals through the `NavigateToPose` action and plans/controls robot motion.
5. RViz2 visualizes the robot, map, TF, scan, path, costmaps, and frontier markers.

## Data Flow

```text
/scan + /odom + /tf
        |
        v
SLAM Toolbox
        |
        v
/map
        |
        v
m-explore-ros2 frontier search
        |
        v
/navigate_to_pose action
        |
        v
Nav2 planner/controller/recovery stack
        |
        v
/cmd_vel
        |
        v
TurtleBot3 Gazebo diff-drive plugin
```

## SLAM Toolbox Role

SLAM Toolbox provides online mapping in simulation. It publishes `/map` and map metadata while maintaining the transform relationship needed by Nav2. The baseline uses SLAM mode rather than loading a static map because the target behavior is exploration in an initially unknown environment.

## m-explore-ros2 Role

m-explore-ros2 implements frontier-based exploration. It detects frontier candidates in the occupancy grid and publishes visualization markers on `/explore/frontiers`. It also sends navigation goals to Nav2 through `/navigate_to_pose`.

## Nav2 Role

Nav2 provides lifecycle-managed planning, control, smoothing, behavior, and waypoint/navigation action servers. In this baseline, Nav2 is the motion execution layer. m-explore chooses goals; Nav2 computes and follows feasible paths.

## Why This Is a Ground Robot Baseline

The stack exercises the core contracts needed for a ground unmanned vehicle exploration system:

- laser sensing and odometry
- online map growth
- frontier selection
- global/local planning
- velocity command generation
- RViz observability
- repeatable simulation tests

The baseline intentionally avoids real hardware interfaces. It is suitable as a stable checkpoint before replacing the TurtleBot3 simulation model with a project-specific ground vehicle model and controller bridge.
