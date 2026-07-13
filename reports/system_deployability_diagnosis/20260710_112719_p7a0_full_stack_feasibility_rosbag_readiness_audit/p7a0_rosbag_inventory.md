# P7A0 Rosbag Inventory

real_bag_found=YES
bag_count=4
bag_runtime_test=NOT_RUN in P7A0 because `P7A0_ALLOW_BAG_PLAY` was not set.
best_bag_candidate=/home/nuaa/ZHY/FUEL_PLANNER/bags/real_interface_test_20260604_161104

| Path | Storage | Duration | Start/End | Topics | Message Counts | Compatibility |
|---|---|---:|---|---|---|---|
| `/home/nuaa/ZHY/FUEL_PLANNER/bags/real_interface_test_20260604_155925` | sqlite3 | 11.699 s | Jun 4 2026 15:59:25 to 15:59:37 | `/mapping/global_cloud` PointCloud2, `/state_estimation` Odometry, FUEL path/status topics | 846 total; cloud 23; odom 234 | PointCloud2+odom present, no TF/static, too short |
| `/home/nuaa/ZHY/FUEL_PLANNER/bags/real_interface_test_20260604_161104` | sqlite3 | 11.650 s | Jun 4 2026 16:11:04 to 16:11:16 | `/mapping/global_cloud` PointCloud2, `/state_estimation` Odometry, FUEL path/status topics | 832 total; cloud 23; odom 234 | best candidate; still missing TF/static |
| `/home/nuaa/ZHY/FUEL_PLANNER_V2/bags/real_interface_test_20260604_155925` | sqlite3 | 11.699 s | duplicate content of FUEL_PLANNER 155925 | same | same | duplicate |
| `/home/nuaa/ZHY/FUEL_PLANNER_V2/bags/real_interface_test_20260604_161104` | sqlite3 | 11.650 s | duplicate content of FUEL_PLANNER 161104 | same | same | duplicate |

Topic class summary:

- PointCloud2 topics: `/mapping/global_cloud`, about 1.97 Hz.
- Odometry topics: `/state_estimation`, about 20.1 Hz.
- Pose topics: `/fuel/waypoint` PoseStamped, about 9.9-10.1 Hz.
- TF topics: none.
- IMU topics: none.
- Camera topics: none.
- GPS topics: none.
- Map topics: `/mapping/global_cloud` is likely processed/global cloud; not raw LiDAR.

The discovered bags are useful for limited replay/shadow ingestion but not complete localization-TF-frontier exploration validation.
