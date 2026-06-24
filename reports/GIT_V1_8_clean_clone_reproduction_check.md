# GIT-V1-8 Clean Clone Reproduction Check

Generated: 2026-06-24T16:23:52+08:00

## Preferred Path Attempt

```bash
cd /home/nuaa/ZHY && rm -rf GROUND_Planning_clone_verify && cp -a Ground_Explore_v1 GROUND_Planning_clone_verify
```

```text
cp: 无法创建目录 'GROUND_Planning_clone_verify': 只读文件系统

```
exit_code=1

Preferred path unavailable in current sandbox; falling back to /tmp.

## Fallback Path Attempt

```bash
rm -rf /tmp/GROUND_Planning_clone_verify && cp -a /home/nuaa/ZHY/Ground_Explore_v1 /tmp/GROUND_Planning_clone_verify
```

```text

```
exit_code=0

## Build From Clean Copy

```bash
cd /tmp/GROUND_Planning_clone_verify && rm -rf ros2_ws/build ros2_ws/install ros2_ws/log test-log/latest && bash scripts/build_ground_explore.sh
```

```text
Starting >>> explore_lite_msgs
Finished <<< explore_lite_msgs [5.74s]
Starting >>> explore_lite
Finished <<< explore_lite [19.9s]

Summary: 2 packages finished [26.0s]
explore_lite
explore_lite_msgs

```
exit_code=0

## README Command Sanity

- README contains clone command: PASS
- README contains build command: PASS
- Build script result: PASS
