# GIT-V1-1 Current Version Audit

Generated: 2026-06-24T16:19:59+08:00
Workspace: /home/nuaa/ZHY/Ground_Explore_v1


## Command
```bash
cd /home/nuaa/ZHY/Ground_Explore_v1 && pwd
```

### Output
```text
/home/nuaa/ZHY/Ground_Explore_v1

```
exit_code=0

## Command
```bash
cd /home/nuaa/ZHY/Ground_Explore_v1 && ls -la
```

### Output
```text
总计 96
drwxrwxr-x 12 nuaa nuaa  4096 Jun 24 16:19 .
drwxrwxr-x 32 nuaa nuaa  4096 Jun 24 15:03 ..
dr-xr-xr-x  2 nuaa nuaa    40 Jun 24 16:19 .agents
dr-xr-xr-x  2 nuaa nuaa    40 Jun 24 16:19 .codex
dr-xr-xr-x  2 nuaa nuaa    40 Jun 24 16:19 .git
-rw-rw-r--  1 nuaa nuaa 60657 Jun 24 15:49 latest_ground_explore_debug_package.tar.gz
drwxrwxr-x  4 nuaa nuaa  4096 Jun 24 15:10 log
drwxrwxr-x  2 nuaa nuaa  4096 Jun 24 15:08 logs
drwxrwxr-x  2 nuaa nuaa  4096 Jun 24 16:19 reports
drwxrwxr-x  6 nuaa nuaa  4096 Jun 24 15:12 ros2_ws
drwxrwxr-x  2 nuaa nuaa  4096 Jun 24 15:20 scripts
drwxrwxr-x  8 nuaa nuaa  4096 Jun 24 15:31 test-home
drwxrwxr-x  3 nuaa nuaa  4096 Jun 24 15:09 test-log

```
exit_code=0

## Command
```bash
cd /home/nuaa/ZHY/Ground_Explore_v1 && find . -maxdepth 3 -print | sort | sed "s#^./##" | head -500
```

### Output
```text
.
.agents
.codex
.git
latest_ground_explore_debug_package.tar.gz
log
log/COLCON_IGNORE
log/latest
log/latest_version-check
logs
logs/codex_auto_yes.log
log/version-check_2026-06-24_15-09-37
log/version-check_2026-06-24_15-09-37/logger_all.log
log/version-check_2026-06-24_15-10-56
log/version-check_2026-06-24_15-10-56/logger_all.log
reports
reports/G1_environment_audit.md
reports/G2_source_checkout.md
reports/G3_dependency_install.md
reports/G4_colcon_build.md
reports/G5_scripts.md
reports/G6_smoke_test_180s.md
reports/G7_rviz_visual_check.md
reports/G8_issue_fix_log.md
reports/GIT_V1_1_current_version_audit.md
reports/GROUND_EXPLORE_V1_FINAL_REPORT.md
ros2_ws
ros2_ws/build
ros2_ws/build/.built_by
ros2_ws/build/COLCON_IGNORE
ros2_ws/build/explore_lite
ros2_ws/build/explore_lite_msgs
ros2_ws/build/multirobot_map_merge
ros2_ws/install
ros2_ws/install/COLCON_IGNORE
ros2_ws/install/.colcon_install_layout
ros2_ws/install/explore_lite
ros2_ws/install/explore_lite_msgs
ros2_ws/install/local_setup.bash
ros2_ws/install/local_setup.ps1
ros2_ws/install/local_setup.sh
ros2_ws/install/_local_setup_util_ps1.py
ros2_ws/install/_local_setup_util_sh.py
ros2_ws/install/local_setup.zsh
ros2_ws/install/setup.bash
ros2_ws/install/setup.ps1
ros2_ws/install/setup.sh
ros2_ws/install/setup.zsh
ros2_ws/log
ros2_ws/log/build_2026-06-24_15-12-27
ros2_ws/log/build_2026-06-24_15-18-20
ros2_ws/log/COLCON_IGNORE
ros2_ws/log/latest
ros2_ws/log/latest_build
ros2_ws/src
ros2_ws/src/m-explore-ros2
scripts
scripts/check_ground_explore_topics.sh
scripts/env_ground_explore.sh
scripts/run_m_explore.sh
scripts/run_rviz.sh
scripts/run_smoke_test_180s.sh
scripts/run_tb3_nav2_slam.sh
test-home
test-home/.config
test-home/.config/fcitx
test-home/.config/pulse
test-home/.gazebo
test-home/.gazebo/server-11345
test-home/.ignition
test-home/.ros
test-home/.rviz2
test-home/.rviz2/persistent_settings
test-home/.sdformat
test-home/.sdformat/sdformat.log
test-log
test-log/latest
test-log/latest/gzserver_headless_probe.log
test-log/latest/m_explore.log
test-log/latest/ros
test-log/latest/rviz.log
test-log/latest/smoke_test_180s_summary.md
test-log/latest/tb3_nav2_slam.log
test-log/latest/topic_check.md

```
exit_code=0

## Command
```bash
source /opt/ros/humble/setup.bash && ros2 --version || true
```

### Output
```text
usage: ros2 [-h] [--use-python-default-buffering]
            Call `ros2 <command> -h` for more detailed usage. ...
ros2: error: unrecognized arguments: --version

```
exit_code=0

## Command
```bash
lsb_release -a || true
```

### Output
```text
No LSB modules are available.
Distributor ID:	Ubuntu
Description:	Ubuntu 22.04.5 LTS
Release:	22.04
Codename:	jammy

```
exit_code=0

## Command
```bash
uname -a || true
```

### Output
```text
Linux nuaa-dell 6.8.0-124-generic #124~22.04.1-Ubuntu SMP PREEMPT_DYNAMIC Tue May 26 21:05:19 UTC  x86_64 x86_64 x86_64 GNU/Linux

```
exit_code=0

## Command
```bash
test -d ros2_ws/src/m-explore-ros2 && echo "m-explore source exists"
```

### Output
```text
m-explore source exists

```
exit_code=0

## Command
```bash
test -f scripts/env_ground_explore.sh && echo "env script exists"
```

### Output
```text
env script exists

```
exit_code=0

## Command
```bash
test -f scripts/run_tb3_nav2_slam.sh && echo "nav2 slam script exists"
```

### Output
```text
nav2 slam script exists

```
exit_code=0

## Command
```bash
test -f scripts/run_m_explore.sh && echo "m-explore script exists"
```

### Output
```text
m-explore script exists

```
exit_code=0

## Command
```bash
test -f scripts/run_rviz.sh && echo "rviz script exists"
```

### Output
```text
rviz script exists

```
exit_code=0

## Command
```bash
test -f scripts/run_smoke_test_180s.sh && echo "smoke test script exists"
```

### Output
```text
smoke test script exists

```
exit_code=0

## Command
```bash
test -f reports/GROUND_EXPLORE_V1_FINAL_REPORT.md && echo "final report exists"
```

### Output
```text
final report exists

```
exit_code=0

## Command
```bash
cd ros2_ws/src/m-explore-ros2 && git rev-parse HEAD || true
```

### Output
```text
326cf8a0b487c34246bb8f3326afbcd69576dc60

```
exit_code=0

## Command
```bash
sed -n "/^## Result Matrix/,$p" test-log/latest/smoke_test_180s_summary.md || true
```

### Output
```text
sed: -e 表达式 #1, 字符 20: 意外的“,”↵

```
exit_code=0

## User RViz Observation Freeze

- RViz manual observation: PASS.
- `/map` expansion observed: YES.
- Robot moves toward unknown frontier boundaries: YES.
- `/explore/frontiers` expected to appear continuously during exploration: YES/observed by workflow.
- Fast `No frontiers found`: NO.
- Occasional stuck then replanning: YES.
- Return to initial pose after exploration: YES.
- Known issue: replanning speed is still not fast enough; occasional stuck states recover later.
- This archive round explicitly does not optimize algorithms, Nav2 parameters, or m-explore behavior.

## Corrected Smoke Test Matrix Extraction

```text

colcon_build=PASS
nav2_launch=PASS
slam_map_topic=PASS
odom_topic=PASS
scan_topic=PASS
explore_node=PASS
frontier_topic=PASS
navigate_to_pose_action=PASS
cmd_vel_nonzero_seen=PASS
odom_moved_distance_m=0.317
odom_moved_distance_ge_0_3=PASS
map_received=PASS
smoke_test_180s=PASS

Finished: 2026-06-24T15:45:55+08:00

```
