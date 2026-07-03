# V8 Root Cause Audit From V7 Failure

Generated: 2026-07-01

V7 is not an explore_lite single-point failure. The v7 package showed that manual goal and explore_lite were correctly gated and did not run because the lower-level simulation state was not trustworthy.

Minimum blockers from v7:

- stale process and stale TF contamination risk remained; old robot_state_publisher processes were visible alongside the current run.
- robot odom/base coordinates drifted far from requested spawn pose: requested spawn was 2.5,2.5,0.01, but observed odom->base was approximately 220.008,-5.123,0.009.
- map->odom was physically invalid: translation approximately -26.593,-197.905,63.336 with roll approximately -59.216 degrees and pitch approximately 17.717 degrees.
- Gazebo model/entity state was not reliably available, so roll/pitch was not measured by the scripts.
- user visually observed robot flipping, but the script reported pose_stability=UNKNOWN because it did not obtain entity pose.
- TF did not close; selected_robot_base_frame=NONE and tf_chain_ready=FAIL.
- manual/explore were not started, which was correct given the invalid physics and TF state.

V8 must be physics-first. It must not begin by tuning explore_lite. The required order is:

clean old graph
single Gazebo
bounded spawn
physics stable
odom close to spawn
TF minimal stable
SLAM map stable
Nav2 active
manual goal movement
explore_lite frontier/goal/path/movement
