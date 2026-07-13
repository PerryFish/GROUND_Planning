# P7A1 Interface Contract

interface_contract_created=PASS
contract_template=/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/reports/system_deployability_diagnosis/20260710_124728_p7a1_rosbag_topic_tf_adapter_prep/proposed_config/p7a1_real_bag_interface_contract.yaml
bag_profiles_created=PASS
bag_profile_directory=/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/reports/system_deployability_diagnosis/20260710_124728_p7a1_rosbag_topic_tf_adapter_prep/proposed_config/real_bag_profiles

Canonical real-bag topics:

- `/bimodal/real/points`
- `/bimodal/real/odom`
- `/bimodal/real/localization_pose`
- `/bimodal/real/interface_status`

Existing pipeline bridge targets:

- `/bimodal/points`
- `/bimodal/points_map_frame`

Required defaults:

- `allow_static_map_odom=false`
- `synthetic_fallback_allowed=false`
- `static_extrinsic_source=UNRESOLVED` unless provided by bag/config/URDF/calibration

The current best bag uses a registered map-frame cloud. It does not require sensor extrinsic for direct map-frame smoke, but it cannot validate the raw sensor transform chain.
