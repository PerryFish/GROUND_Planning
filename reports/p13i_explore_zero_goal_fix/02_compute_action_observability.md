# Compute action observability

The planner process and Navfn lifecycle were active, but the old helper assumed a multiline action-server list. ROS 2 Humble reports inline counts such as `Action servers: 1`, so the helper returned zero and waited unnecessarily.

The parser now supports inline counts 0/1/2 and multiline blocks, returns numeric stdout only, maps a genuinely missing action to zero, and preserves unrelated CLI failure as rc 32. The next run captures global and namespaced action info, action list with types, and planner node info.

The planner remap is not changed without online name evidence. Static expectation after the parser fix is one global `/compute_path_to_pose` server, pending host confirmation.

