# Accumulator Design

Validation script: `reproduction_scripts/p11_registered_cloud_accumulator.py`.

Implemented features:
- subscribes `/cloud_registered`
- configurable sensor QoS
- finite point filtering
- min/max range filtering
- voxel hash deduplication
- configurable voxel size and max voxel count
- periodic full map publication
- increment publication
- transient_local full map publisher
- final ASCII PCD flush on SIGINT
- CSV metrics for every input cloud

The node does not synthesize points and does not alter FAST-LIVO odometry. It accumulates real registered cloud output from the real rosbag replay.
