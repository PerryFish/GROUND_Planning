
# P7A1 Adapter Implementation Plan Template

This file is a report-side implementation plan because `/home/nuaa/ZHY/3DPlanner_FULL` is read-only in the current sandbox.

Planned files when the project is writable:

- `Map/config/p7a1_real_bag_interface_contract.yaml`
- `Map/config/real_bag_profiles/<profile>.yaml`
- `Map/ros2_ws/src/bimodal_3d_map_adapter/bimodal_3d_map_adapter/p7a_pose_to_odom_adapter_node.py`
- `Map/ros2_ws/src/bimodal_3d_map_adapter/bimodal_3d_map_adapter/p7a_odom_tf_adapter_node.py`
- `scripts/p7a1_select_bag_profile.sh`
- `scripts/p7a1_inspect_bag_frames.sh`
- `scripts/run_p7a1_real_bag_interface_smoke.sh`
- `scripts/check_p7a1_real_bag_interface_status.sh`
- `scripts/run_p7a1_rosbag_topic_tf_adapter_validation.sh`

Critical defaults:

- `synthetic_fallback_allowed=false`
- `allow_static_map_odom=false`
- no zero sensor extrinsic publication
- duplicate TF publisher guard enabled
