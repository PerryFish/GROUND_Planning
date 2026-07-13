# Frontier cycle assessment

Current counts are all zero because explore blocked before `create_wall_timer()` and the initial `makePlan()`. This is not evidence that FrontierSearch returned zero candidates.

With `P13I_DIAGNOSTIC=1`, the launcher enables the existing DEBUG logs. The runtime analyzer counts full-map callbacks, `found N frontiers` cycles, candidates, and `Sending goal to move base` attempts without modifying explore_lite source or algorithm output.

