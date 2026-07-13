# Ground Explore V4 Host Visual v2 Report

Generated: 2026-06-30

## 1. Current Problem

Gazebo/RViz can open from the host GUI terminal, but planning does not execute and RViz cannot show RobotModel. The previous `run_tb3_nav2_slam_visual_clean.sh` path also segfaulted at `ros2 launch` after enabling FastDDS UDP-only XML and overriding GUI-related runtime directories.

## 2. H0 Segfault Audit

ros2_launch_segfault_before=YES
segfault_command=ros2 launch nav2_bringup tb3_simulation_launch.py slam:=True headless:=False use_rviz:=False
script_overrides_HOME_before=YES
fastdds_udp_only_enabled_before=YES
script_overrides_XAUTHORITY_before=NO
script_overrides_XDG_RUNTIME_DIR_before=NO
must_create_pristine_visual_v2=YES

Likely cause: the previous clean visual script changed `HOME`, `ROS_HOME`, and `ROS_LOG_DIR`, and enabled FastDDS UDP-only XML by default. That is too invasive for host GUI Gazebo/RViz.

## 3. H1 Host Visual v2 Environment

Created:

- `scripts/env_ground_explore_host_visual_v2.sh`

Verified in this shell:

env_preserves_real_HOME=PASS
env_preserves_DISPLAY=PASS
env_preserves_XAUTHORITY=PASS
env_preserves_XDG_RUNTIME_DIR=PASS
a_dwa_removed_from_env=PASS
fastdds_udp_only_default_disabled=PASS

The v2 env preserves real host GUI variables and removes A_DWA pollution from ROS/Gazebo paths. It defaults to `rmw_fastrtps_cpp` without `FASTRTPS_DEFAULT_PROFILES_FILE`.

## 4. H2 Minimal Gazebo GUI

Executed:

```bash
bash scripts/run_gazebo_gui_minimal_v2.sh
```

Result in this restricted execution shell:

gazebo_gui_minimal_v2=FAIL
gzserver_alive=FAIL
gzclient_alive=PASS
gzserver_exit_255=NO
gazebo_segfault=NO
fastdds_shm_error=NO
getifaddrs_error=YES

Important script fix: the first H2 attempt exposed a bad cleanup pattern, `pkill -f "gazebo"`, because it could match the script name itself. The v2 scripts now use narrower cleanup patterns and no longer use bare `pkill -f "gazebo"`.

## 5. H3 Official TB3 Simulation Host Visual v2

Created and executed:

- `scripts/run_tb3_nav2_slam_host_visual_v2.sh`

Result in this restricted execution shell:

tb3_host_visual_v2=FAIL
ros2_launch_segfault_after=NO
fastdds_udp_only_enabled=NO
env_preserves_real_HOME=PASS
gzserver_alive=FAIL
gzclient_alive=FAIL
turtlebot_spawned=FAIL
tf_map_base=FAIL
nav2_lifecycle_active=FAIL
navigate_to_pose_action=FAIL

The current shell-specific root cause is:

```text
OSError: [Errno 30] Read-only file system: '/home/nuaa/.ros/log/...'
```

Because host visual v2 intentionally preserves real `HOME`, ROS launch tries to write to `~/.ros/log`. In the Codex restricted shell, `/home/nuaa/.ros/log` is read-only. This is not a valid host GUI terminal failure; run the H3 command from the host GUI terminal.

## 6. H4 Split Bringup

Created:

- `scripts/run_tb3_split_visual_bringup_v2.sh`

Not executed in this restricted shell because H2/H3 were blocked at Gazebo/launch environment level. Use it only if the preferred H3 command still segfaults or `gzserver` exits 255 in the host GUI terminal.

## 7. H5 RViz

Created:

- `scripts/run_rviz_host_visual_v2.sh`
- `rviz/ground_explore_v4_visual.rviz`

Not executed because visual core did not pass. RViz should be started only after `robot_description`, `joint_states`, `/map`, `/scan`, and `map -> base` TF are available.

## 8. H6 Manual Goal

Created:

- `scripts/run_manual_goal_host_visual_v2.sh`

Not executed because visual core did not pass. It generates a current-TF-based forward goal at 0.4 m, falling back to 0.25 m.

## 9. H7 explore_lite

Created:

- `scripts/run_m_explore_host_visual_v2.sh`

Not executed because manual goal did not pass. It uses `config/explore_lite_ground_v4.yaml` and samples frontiers, goals, cmd_vel, and odom for 120 seconds.

## 10. Files Added Or Modified

Added:

- `scripts/env_ground_explore_host_visual_v2.sh`
- `scripts/run_gazebo_gui_minimal_v2.sh`
- `scripts/run_tb3_nav2_slam_host_visual_v2.sh`
- `scripts/run_tb3_split_visual_bringup_v2.sh`
- `scripts/run_rviz_host_visual_v2.sh`
- `scripts/run_manual_goal_host_visual_v2.sh`
- `scripts/run_m_explore_host_visual_v2.sh`
- `scripts/print_host_visual_v2_commands.sh`
- `reports/H0_visual_segfault_audit.md`
- `reports/H1_host_visual_v2_env.md`
- `reports/H2_gazebo_gui_minimal_v2.md`
- `reports/H3_tb3_host_visual_v2_startup.md`
- `reports/H4_split_visual_bringup_v2.md`
- `reports/H5_rviz_host_visual_v2.md`
- `reports/H6_manual_goal_host_visual_v2.md`
- `reports/H7_m_explore_host_visual_v2.md`
- `reports/H8_host_visual_v2_commands.md`

Modified:

- `scripts/run_gazebo_gui_minimal_v2.sh`, `scripts/run_tb3_nav2_slam_host_visual_v2.sh`, and `scripts/run_tb3_split_visual_bringup_v2.sh` use safer Gazebo cleanup patterns.

No m-explore source was modified. No system Nav2, Gazebo, or SLAM Toolbox source was modified.

## 11. Current Minimal Unclosed Link

The smallest unclosed link is host GUI Gazebo/TB3 visual startup. The new v2 scripts now remove A_DWA pollution and preserve the real GUI environment, but they must be run in the real host GUI terminal because the restricted shell cannot write `~/.ros/log`.

## 12. Recommended Next Step

Run preferred Terminal 1 in the host Ubuntu GUI terminal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_nav2_slam_host_visual_v2.sh
```

If that command still segfaults or shows `gzserver_exit_255=YES`, run the split fallback:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_split_visual_bringup_v2.sh
```

Only after visual core passes, run RViz:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_rviz_host_visual_v2.sh
```

Then manual goal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_manual_goal_host_visual_v2.sh
```

Then explore_lite:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_m_explore_host_visual_v2.sh
```
