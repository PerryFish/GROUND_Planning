# Validation Launch Inventory

- `ground_mapping_bridge_readonly.launch.py`: readonly adapter/bridge/projection/status monitor.
- `p4_nav2_planner_only_shadow.launch.py`: guarded planner-only shadow, not executed because P5/P6 blocked.
- `p5_rosbag_replay_adapter_planner_validation.launch.py`: guarded against synthetic/controller/BT navigator, not executed to planner because map/TF unavailable.
