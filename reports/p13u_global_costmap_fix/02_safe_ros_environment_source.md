# Safe ROS Environment Source

`p13c_safe_source_ros_environment` records whether nounset was enabled, disables it while sourcing ROS, runtime and workspace setup files, then restores the original state. This covers an undefined `AMENT_TRACE_SETUP_FILES` without weakening nounset for the caller.
