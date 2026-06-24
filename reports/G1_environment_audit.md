# G1 Environment Audit

Generated: 2026-06-24T15:09:35+08:00
Workspace: /home/nuaa/ZHY/Ground_Explore_v1


## Command
```bash
pwd
```

### Output
```text
/home/nuaa/ZHY/Ground_Explore_v1

```
exit_code=0

## Command
```bash
ls -la
```

### Output
```text
总计 20
drwxrwxr-x  8 nuaa nuaa 4096 Jun 24 15:09 .
drwxrwxr-x 32 nuaa nuaa 4096 Jun 24 15:03 ..
dr-xr-xr-x  2 nuaa nuaa   40 Jun 24 15:09 .agents
dr-xr-xr-x  2 nuaa nuaa   40 Jun 24 15:09 .codex
dr-xr-xr-x  2 nuaa nuaa   40 Jun 24 15:09 .git
drwxrwxr-x  2 nuaa nuaa 4096 Jun 24 15:08 logs
drwxrwxr-x  2 nuaa nuaa 4096 Jun 24 15:09 reports
drwxrwxr-x  3 nuaa nuaa 4096 Jun 24 15:09 test-log

```
exit_code=0

## Command
```bash
find . -maxdepth 3 -print | sort | sed "s#^./##" | head -300
```

### Output
```text
.
.agents
.codex
.git
logs
logs/codex_auto_yes.log
reports
reports/G1_environment_audit.md
test-log
test-log/latest

```
exit_code=0

## Command
```bash
git status --short || true
```

### Output
```text
 D ../TARE/src/autonomous_exploration_development_environment
?? ../../.altair/
?? ../../.anaconda/
?? ../../.bash_history
?? ../../.bash_logout
?? ../../.bashrc
?? ../../.cache/
?? ../../.codex-npmjs-141/
?? ../../.codex/
?? ../../.com.zerog.registry.xml
?? ../../.conda/
?? ../../.condarc
?? ../../.condarc.swp
?? ../../.config/
?? ../../.continuum/
?? ../../.cursor/
?? ../../.cursor_free_data
?? ../../.dbus/
?? ../../.dotnet/
?? ../../.gazebo/
?? ../../.gitconfig
?? ../../.gnome/
?? ../../.gnupg/
?? ../../.ipython/
?? ../../.java/
?? ../../.keras/
?? ../../.labelImgSettings.pkl
?? ../../.lesshst
?? ../../.lingma/
?? ../../.local/
?? ../../.modelscope/
?? ../../.npm/
?? ../../.npmrc
?? ../../.nutstore/
?? ../../.nv/
?? ../../.ollama/
?? ../../.paddlex/
?? ../../.pam_environment
?? ../../.pip/
?? ../../.pki/
?? ../../.presage/
?? ../../.profile
?? ../../.pycharm_helpers/
?? ../../.python_history
?? ../../.ros/
?? ../../.rviz2/
?? ../../.sdformat/
?? ../../.sibr/
?? ../../.sogouinput/
?? ../../.ssh/
?? ../../.streamlit/
?? ../../.sudo_as_admin_successful
?? ../../.swt/
?? ../../.thunderbird/
?? ../../.triton/
?? ../../.var/
?? ../../.vscode/
?? ../../.wdm/
?? ../../.wget-hsts
?? ../../.xinputrc
?? ../../2026/
?? ../../=8.2.34
?? ../../BEV/
?? ../../BEVDepth/
?? ../../BEVDepth_base/
?? ../../BEVDepth_elevation/
?? ../../CHJ/
?? ../../Desktop/
?? ../../Documents/
?? ../../Downloads/
?? ../../Oray/
?? ../../Pictures/
?? ../../Public/
?? ../../Python/
?? ../../README.md
?? ../../ROS2/
?? ../../Videos/
?? ../3DPlanner/
?? ../AIR_3D_PLANNING_CLEAN/
?? ../AIR_3D_PLANNING_CLEAN_REPORTS/
?? ../AIR_3D_PLANNING_OPEN/
?? ../A_DWA/
?? ../A_DWA_Explore/
?? ../EGO_Planner_ws/
?? "../EGO_Planner_ws\357\274\210works\357\274\211/"
?? ../ERRT/
?? ../ERRT_v2.zip
?? ../FUEL_PLANNER/
?? ../FUEL_PLANNER_V2/
?? ../FUEL_PLANNER_V3/
?? ./
?? ../TARE.zip
?? ../TARE/.gitignore
?? ../TARE/ALGORITHM_IMPROVEMENT_LOG.md
?? ../TARE/DEPLOYMENT_LOG.md
?? ../TARE/autonomous_exploration_development_environment-humble.zip
?? ../TARE/docs/
?? ../TARE/scripts/
?? ../TARE/src/TARE_Workspace_Optimized/
?? ../TARE/test_home/
?? ../TARE/test_logs/
?? ../TARE_V1/
?? ../TARE_V2_AIR/
?? ../TARE_V3_AIR_EXPLORE/
?? ../TARE_Workspace_V1_git/
?? ../TARE_colcon_cache_backup/
?? ../TARE_src_backup_before_colcon/
?? ../autonomous_exploration_development_environment/
?? ../github_clone_test/
?? ../github_clone_test_dense50/
?? ../squashfs-root/
?? ../../bevdepth_env.yaml
?? ../../bevdepth_requirements_freeze.txt
?? ../../drivestudio/
?? ../../gpt_oss_(20b)_grpo.py
?? ../../install_environment.sh
?? ../../intel/
?? ../../java_error_in_pycharm_.hprof
?? ../../mllm/
?? ../../mmcv/
?? ../../mmdetection3d-old-failed/
?? ../../mmdetection3d/
?? ../../opencv_build/
?? ../../physicsai_solver_prefs.json
?? ../../projects/
?? ../../ros2_ws/
?? ../../snap/
?? ../../strain_normal0.png
?? ../../strain_not_normal0.png
?? ../../stress_normal0.png
?? ../../stress_not_normal.png
?? ../../sunloginclientshell-10.1.1.28779-amd64.deb
?? ../../sxr/
?? ../../total_normal0.png
?? ../../total_not_normal0.png
?? ../../unet/
?? ../../vjepa2/
?? ../../zz_leon/

```
exit_code=0

## Command
```bash
lsb_release -a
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
uname -a
```

### Output
```text
Linux nuaa-dell 6.8.0-124-generic #124~22.04.1-Ubuntu SMP PREEMPT_DYNAMIC Tue May 26 21:05:19 UTC  x86_64 x86_64 x86_64 GNU/Linux

```
exit_code=0

## Command
```bash
source /opt/ros/humble/setup.bash && ros2 --version
```

### Output
```text
usage: ros2 [-h] [--use-python-default-buffering]
            Call `ros2 <command> -h` for more detailed usage. ...
ros2: error: unrecognized arguments: --version

```
exit_code=2

## Command
```bash
source /opt/ros/humble/setup.bash && printenv | grep -E "ROS|RMW|GAZEBO|TURTLEBOT" || true
```

### Output
```text
ROS_VERSION=2
ROS_PYTHON_VERSION=3
TURTLEBOT3_MODEL=waffle
ROS_LOCALHOST_ONLY=0
GAZEBO_MODEL_PATH=/home/nuaa/ZHY/A_DWA/install/turtlebot3_gazebo/share/turtlebot3_gazebo/models:/usr/share/gazebo-11/models:/home/nuaa/ZHY/A_DWA/install/turtlebot3_gazebo/share/turtlebot3_gazebo/models
ROS_DISTRO=humble

```
exit_code=0

## Command
```bash
gazebo --version || true
```

### Output
```text
Error opening log file: "/home/nuaa/.gazebo/client-11345/gzclient.log"
Gazebo multi-robot simulator, version 11.10.2
Copyright (C) 2012 Open Source Robotics Foundation.
Released under the Apache 2 License.
http://gazebosim.org


Error opening log file: "/home/nuaa/.gazebo/server-11345/gzserver.log"
Gazebo multi-robot simulator, version 11.10.2
Copyright (C) 2012 Open Source Robotics Foundation.
Released under the Apache 2 License.
http://gazebosim.org



```
exit_code=0

## Command
```bash
rviz2 --version || true
```

### Output
```text
rviz2: Unknown option 'version'.

```
exit_code=0

## Command
```bash
colcon version-check || true
```

### Output
```text

```
exit_code=130
NOTE: interrupted after >30s; rerun below with timeout.

## Command
```bash
timeout 20s colcon version-check || true
```

### Output
```text
colcon-cmake: Failed to reach server

```
exit_code=0

## Command
```bash
rosdep --version || true
```

### Output
```text
0.26.0

```
exit_code=0
