# Ground Explore V1 Reproduction Guide

## Clone

```bash
git clone https://github.com/PerryFish/GROUND_Planning.git
cd GROUND_Planning
```

## Install Dependencies

```bash
bash scripts/install_ground_explore_deps.sh
```

If non-interactive `sudo` is not available, the script prints the exact manual apt command. Run it in a normal terminal, then rerun the script.

## Build

```bash
bash scripts/build_ground_explore.sh
```

Expected package visibility:

```text
explore_lite
explore_lite_msgs
```

## Run Gazebo + Nav2 + SLAM

Terminal 1:

```bash
bash scripts/run_tb3_nav2_slam.sh
```

This starts TurtleBot3 Gazebo, SLAM Toolbox, and Nav2. The script runs Gazebo/Nav2 headless and disables Nav2's embedded RViz launch so it can run in restricted DISPLAY environments.

## Run m-explore

Terminal 2:

```bash
bash scripts/run_m_explore.sh
```

The script waits for:

- `/map`
- `/tf`
- `/scan`
- `/odom`
- `/navigate_to_pose`

Then it starts `explore_lite`.

## Run RViz

Terminal 3:

```bash
bash scripts/run_rviz.sh
```

Recommended displays:

- Fixed Frame: `map`
- Map: `/map`
- TF
- RobotModel
- LaserScan: `/scan`
- Path: `/plan`, `/local_plan`, `/received_global_plan`, `/transformed_global_plan`
- MarkerArray: `/explore/frontiers`
- Costmaps: `/global_costmap/costmap`, `/local_costmap/costmap`

## Verify Topics and Smoke Test

```bash
bash scripts/check_ground_explore_topics.sh
bash scripts/run_smoke_test_180s.sh
```

## Common Issues

### DISPLAY or GLX Error

RViz and Gazebo GUI can fail if the OpenGL/GLX environment is not available. The Nav2/Gazebo script runs headless by unsetting `DISPLAY` for Gazebo/Nav2. RViz still needs a working desktop OpenGL environment.

### Gazebo Model Path

The environment script prepends:

```text
/opt/ros/humble/share/turtlebot3_gazebo/models
```

to `GAZEBO_MODEL_PATH`.

### `/map` Not Published

Check that:

- `slam:=True` is used in `tb3_simulation_launch.py`.
- `/scan` exists.
- `/odom` exists.
- TF connects `map`, `odom`, and robot base frames.

### Nav2 Action Missing

Check:

```bash
ros2 action list | grep navigate_to_pose
```

If missing, inspect `test-log/latest/tb3_nav2_slam.log` for lifecycle errors.

### m-explore Does Not Start

`run_m_explore.sh` waits for required topics/actions before launching. Check `test-log/latest/m_explore.log` to see which dependency timed out.
