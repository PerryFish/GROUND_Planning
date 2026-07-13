# Client Lifetime Probe

The probe starts the bounded P13U planner stack, Guard and Explore, then checks source/parameter, debug-log and ROS-graph evidence for at least ten seconds. It never starts controller or BT Navigator and requires zero nonzero cmd_vel.
