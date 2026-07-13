# P13B Exact Failure Analysis

Required counts:

- raw_goal_count=21
- planner_call_count=3
- planner_success_count=3
- planner_failure_count=0
- relocated_goal_count=3
- guard_rejected_count=3
- path_checker_rejected_count=3

Complete traceback pattern occurred 18 times. Exception type: `tf2.ExtrapolationException`. Exception message: lookup would require extrapolation into the past; requested time 1782442998.300184 but earliest available TF data was later.

Line 133 source in previous guard:

```python
robot, comp = self.robot_cell_and_component(cspace)
```

Root cause: `validate_or_relocate()` called `robot_cell_and_component()`, which performed `tf_buffer.lookup_transform(map, base_link, rclpy.time.Time())`. Under simulated bag time and stale/advancing TF buffer this raised extrapolation. The exception was not caught inside the goal callback, so the action callback crashed and left goal state unset.

Raw goal examples: first=-5.132089202762091,9.300746833199458; last=-12.119205052292086,6.728477347765548.

Map/index checks from code audit: previous code did not snapshot map under lock, did not validate map data length, and did not catch TF exceptions. Relocation loop was bounded against array shape and did not show array out-of-bounds in logs. No None unpack or map length mismatch appeared in the traceback. Concurrent map update risk existed because `self.map_msg` was read directly while callbacks could update it.

Planner succeeded for all three relocated goals: path poses 117, 122, 123. Rejection after planner was caused by checker using original `/map` configuration space rather than the planner global costmap, producing PATH_COLLISION_OR_UNKNOWN for all 3 paths.
