# V1C-0 GitHub Baseline Invalidation Notice

Generated: 2026-06-24

## Invalidated Revision

- Repository: `https://github.com/PerryFish/GROUND_Planning`
- Branch: `ground_explore_v1_baseline_rviz_pass`
- Commit: `094be249c237d6f38bca9fc0c2d04800f68696bf`
- Tag: `ground_explore_v1_baseline_rviz_pass_20260624`

## Reason

The previous GitHub revision proves only that the project could build, launch basic ROS2/Gazebo/Nav2/SLAM/m-explore components, and expose expected topics/actions during a short automated smoke test.

It does not prove effective sustained autonomous exploration.

After publication, RViz manual observation showed that the robot does not reliably continue exploration. The robot can plan and RViz can display map/costmap/robot/planning information, but the robot quickly stalls or barely moves, with Navigation2 showing reached-like states such as distance remaining `0.00 m` and time taken `0 s`.

## Status

The old branch/tag must not be used as an engineering-valid baseline for Ground_Explore_v1.

The current status is:

```text
old_github_commit=094be249c237d6f38bca9fc0c2d04800f68696bf
old_github_baseline_status=INVALID_DEPRECATED
runtime_exploration_validated=NO
reason=RViz observation showed exploration stalls and robot motion is unreliable.
```

## Required Follow-up

Ground_Explore_V1C_Emergency_Stuck_And_No_Motion_Fix must diagnose and fix the runtime exploration failure. A new usable version may only be published after V1C passes both headless metrics and RViz manual validation.

No algorithm optimization is performed in this invalidation notice.
