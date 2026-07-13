# Known Goal Probe

`p13u_known_goal_compute_probe.sh` requires a prior successful global-costmap probe. It obtains the start pose from runtime `map -> base_footprint`, sets `use_start=true`, and requests the known goal `(-3.4999996230006225, 9.700000573694705)` through `/p13c/compute_path_to_pose`.

It validates status, error code, pose count, length and frame. The result is explicitly excluded from exploration success.
