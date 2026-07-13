# P7A1 Rosbag Candidate Ranking

all_bags_inventoried=PASS
bag_count=4
qualified_bag_count=0

| Rank | Score | Qualification | Bag | Main Missing Items |
|---:|---:|---|---|---|
| 1 | 180 | PARTIAL | `/home/nuaa/ZHY/FUEL_PLANNER/bags/real_interface_test_20260604_155925` | /tf, /tf_static, duration_lt_180s, pointcloud_rate_lt_5Hz, movement_lt_10m, turning_not_observed |
| 2 | 180 | PARTIAL | `/home/nuaa/ZHY/FUEL_PLANNER/bags/real_interface_test_20260604_161104` | /tf, /tf_static, duration_lt_180s, pointcloud_rate_lt_5Hz, movement_lt_10m, turning_not_observed |
| 3 | 180 | PARTIAL | `/home/nuaa/ZHY/FUEL_PLANNER_V2/bags/real_interface_test_20260604_155925` | /tf, /tf_static, duration_lt_180s, pointcloud_rate_lt_5Hz, movement_lt_10m, turning_not_observed |
| 4 | 180 | PARTIAL | `/home/nuaa/ZHY/FUEL_PLANNER_V2/bags/real_interface_test_20260604_161104` | /tf, /tf_static, duration_lt_180s, pointcloud_rate_lt_5Hz, movement_lt_10m, turning_not_observed |

No discovered bag reaches full P7A2 qualification. The best bag is still PARTIAL because it has map-frame PointCloud2 and Odometry but lacks `/tf`, `/tf_static`, raw sensor extrinsics, sufficient duration, pointcloud rate, movement distance, and turning evidence.

Tie-break policy: 155925 and 161104 have equivalent interface score; P7A1 selects 161104 to align with the P7A0 recommended candidate and prior P7A package evidence.
