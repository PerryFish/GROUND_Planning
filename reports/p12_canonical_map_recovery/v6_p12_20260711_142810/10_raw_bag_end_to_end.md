# Raw Bag End-To-End

Raw bag end-to-end was not executed in P12 because the derived bag online ROS replay could not establish DDS communication in the current execution sandbox. Running raw Livox/IMU through FAST-LIVO requires the same ROS graph transport and would fail for the same environmental reason.

No raw rosbag was modified. FAST-LIVO core was not modified or rebuilt.

raw_bag_end_to_end_result=NOT_RUN_BLOCKED_BY_DDS_SOCKET_PERMISSION_AFTER_DERIVED_ONLINE_BLOCKER.
