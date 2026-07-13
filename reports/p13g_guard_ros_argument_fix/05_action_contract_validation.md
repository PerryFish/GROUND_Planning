# Action contract validation

The node creates `ActionServer(self, NavigateToPose, args.navigate_action, ...)` and `ActionClient(self, ComputePathToPose, args.compute_action, ...)`. The launcher passes absolute names `/navigate_to_pose` and `/compute_path_to_pose`, so the `/p13c` node namespace cannot prefix either action.

Argument tests confirm both names remain absolute. The host probe and clean smoke require exactly one `/navigate_to_pose` server before explore_lite can start.

