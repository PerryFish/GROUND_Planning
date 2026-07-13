# Planner Compute Action FQN Root Cause

The smoke exited with code 48 at `VERIFY_COMPUTE_PATH_TO_POSE_ACTION_READY`. The planner process was alive, configured and active. Its action server existed under `/p13c/compute_path_to_pose`, so this was not a Navfn lifecycle or algorithm failure.

Root cause: `ROS2_ACTION_REMAP_SOURCE_USED_RESOLVED_ABSOLUTE_NAME_INSTEAD_OF_RELATIVE_NAME`.

The old manifest also contains `-r /p13c/map:=/map`; planner logging shows `Subscribing to the map topic (/p13c/map)`. That is independent confirmation that resolved absolute source names were not matching these node-created relative names.

Guard and explore were absent only because the strict planner action gate precedes `START_GUARD` and `START_EXPLORE`. They were never launched in this run and are not separate failures.
