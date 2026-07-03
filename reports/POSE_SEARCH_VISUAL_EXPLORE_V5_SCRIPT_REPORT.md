# Pose Search Visual Explore V5 Script Report

Generated: 2026-07-01

## V4 Failure Interpretation

The v4 run opened Gazebo and the robot was visible, but the final summary still showed `spawn_success=FAIL` because the v4 analyzer depended too much on launch log evidence. Runtime evidence showed `/scan=PASS`, `/odom=PASS`, `/joint_states=PASS`, `/map=PASS`, and Nav2 active, so the robot was not completely absent.

The real blockers were:

- robot physical instability in Gazebo, visually reported as flipping/rolling
- TF chain failures: `odom -> base_footprint`, `base_footprint -> base_link`, `map -> odom`, and `map -> base`
- possible mismatch between actual runtime base frame and the base frame assumed by SLAM/Nav2/explore

Therefore v5 no longer treats a missing spawn log as a complete spawn failure when runtime topics prove that TurtleBot3 exists.

## Why Not Fixed Pose

The pose `robot_x=1.0, robot_y=1.0, robot_z=0.01` avoided the original `(-2.0, -0.5)` costmap issue, but it was not physically safe in the current Gazebo world. V5 searches multiple candidate poses and z heights instead of assuming one center pose is valid.

## V5 Additions

V5 adds:

- multi-evidence spawn success analysis
- Gazebo TurtleBot3 pose stability checks using entity/model state when available
- TF frame discovery for `base_footprint` and `base_link`
- dynamic SLAM/Nav2/explore parameter generation from the selected base frame
- safe spawn pose search over multiple x/y/yaw/z candidates
- one-command full pipeline with Ctrl+C final summary and package

## User Command

Run only:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/host_run_pose_search_visual_explore_v5.sh
```

After it finishes, first send:

`/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/POSE_SEARCH_VISUAL_EXPLORE_V5_FINAL_SUMMARY.md`

If that is not enough, upload:

`/home/nuaa/ZHY/Ground_Explore_v4/latest_pose_search_visual_explore_v5_package.tar.gz`
