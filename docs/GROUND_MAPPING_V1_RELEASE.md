# Ground Mapping V1

This branch freezes the validated ROS 2 Humble ground mapping and
planner-only exploration shadow pipeline from:

/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping

Validated baseline:

- P13U global costmap probe: PASS
- P13U known-goal ComputePath probe: PASS
- P13W explore client lifetime probe: PASS
- P13W clean exploration smoke: PASS
- P13X deployment static and mock tests: PASS

Safety scope:

- planner-only shadow
- no controller_server
- no velocity_smoother
- no real BT Navigator control
- no real chassis movement
- no nonzero cmd_vel
