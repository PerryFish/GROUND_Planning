# G8 Issue Fix Log

Generated: 2026-06-24T15:49:15+08:00

## Fix 1: ROS setup with `set -u`

- Symptom: `AMENT_TRACE_SETUP_FILES: unbound variable` when sourcing `/opt/ros/humble/setup.bash`.
- Root cause: ROS setup scripts assume unset variables are allowed; our env script enabled nounset too early.
- Modified file: `scripts/env_ground_explore.sh`.
- Change: temporarily `set +u` around ROS setup sourcing, then restore `set -u`.
- Verification: `bash -lc 'source scripts/env_ground_explore.sh'` exited 0.

## Fix 2: Read-only ROS/Gazebo home logs

- Symptom: ROS launch failed writing `/home/nuaa/.ros/log/...`; Gazebo also attempted home-relative logs.
- Root cause: sandbox allows writes in workspace, not user home.
- Modified file: `scripts/env_ground_explore.sh`.
- Change: set writable `HOME`, `ROS_HOME`, and `ROS_LOG_DIR` under `/home/nuaa/ZHY/Ground_Explore_v1`.
- Verification: `ros2 node list` after sourcing env exited 0 without log write errors.

## Fix 3: Markdown `printf` option parsing

- Symptom: smoke script failed with `printf: - : invalid option`.
- Root cause: bash `printf` treats a format string starting with `-` as an option unless `--` is used.
- Modified files: `scripts/run_smoke_test_180s.sh`, `scripts/check_ground_explore_topics.sh`.
- Change: use `printf --` for markdown bullet output.
- Verification: `bash -n scripts/*.sh` exited 0 and the final smoke test completed.

## Fix 4: Gazebo GLX failure in headless environment

- Symptom: `gzserver` failed with `X_GLXCreateContext`; `/spawn_entity` service never appeared.
- Root cause: current DISPLAY/GLX environment cannot create Gazebo/RViz OpenGL contexts.
- Modified files: `scripts/env_ground_explore.sh`, `scripts/run_tb3_nav2_slam.sh`.
- Change: add software-rendering env vars, run Nav2/Gazebo with `use_rviz:=False headless:=True`, and unset DISPLAY for Gazebo/Nav2 launch.
- Verification: final smoke log shows `SpawnEntity: Successfully spawned entity [turtlebot3_waffle]`, `/odom`, `/scan`, `/map`, `/cmd_vel`, and movement.

## Remaining Environment Limitation

- RViz still fails in this session with GLX context errors. This is recorded as `DISPLAY_ENVIRONMENT_LIMITATION=YES`; headless topic/log verification passed.
