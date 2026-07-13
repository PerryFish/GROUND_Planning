# P7A0 Real Deployment Gap Analysis

| gap_id | module | description | current_status | evidence | severity | required_before_real_bag | required_before_live_sensor | required_before_control | required_before_field | recommended_stage | estimated_effort | notes |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| LOC-01 | Localization | Integrated real localization stack absent | missing | no LIO/VIO/GNSS/scan matching code | BLOCKER | NO | YES | YES | YES | P7C | LARGE | external stack required |
| LOC-02 | Localization | map->odom dynamic estimate absent | proxy identity/static | visual TF guard | HIGH | PARTIAL | YES | YES | YES | P7C | MEDIUM | cannot silently fake |
| LOC-03 | Localization | covariance and health not used | missing | planner ignores covariance | HIGH | NO | YES | YES | YES | P7C | MEDIUM | needed for loss response |
| LOC-04 | Localization | relocalization/loss response absent | missing | no recovery node | BLOCKER | NO | YES | YES | YES | P8C | LARGE | safety critical |
| SEN-01 | Sensors | real LiDAR/camera drivers not integrated | external | bridge only consumes PointCloud2 | HIGH | PARTIAL | YES | YES | YES | P7B | MEDIUM | driver launch needed |
| SEN-02 | Sensors | extrinsic calibration not proven | demo static TF only | no bag /tf_static | BLOCKER | YES | YES | YES | YES | P7A/P7B | MEDIUM | frame contract blocker |
| SEN-03 | Sensors | timestamp/hardware sync not validated | missing | no hardware time evidence | HIGH | YES | YES | YES | YES | P7B | MEDIUM | bag quality gate |
| MAP-01 | Mapping | backend is not SLAM | proxy | octomap_style_voxel | HIGH | NO | PARTIAL | YES | YES | P7D | LARGE | can map with external pose only |
| MAP-02 | Mapping | probabilistic ray clearing/free space absent | proxy | known-free synthetic ray sampling | HIGH | NO | YES | YES | YES | P7D | LARGE | frontier quality depends on this |
| MAP-03 | Mapping | loop closure pose correction unsupported | missing | no pose graph/map correction | HIGH | NO | YES | YES | YES | P7C/P7D | LARGE | map consistency risk |
| MAP-04 | Mapping | map persistence absent | missing | no save/load | MEDIUM | NO | NO | PARTIAL | YES | P7D | MEDIUM | operational requirement |
| MAP-05 | Mapping | dynamic object handling absent | missing | no temporal occupancy decay | HIGH | NO | YES | YES | YES | P8C | LARGE | field safety |
| PLN-01 | Planning | full FUEL not integrated | wrapper only | Python air wrapper | MEDIUM | NO | NO | PARTIAL | YES | P7D | LARGE | acceptable for demo, not final |
| PLN-02 | Planning | full TARE not integrated | wrapper only | Python ground wrapper | MEDIUM | NO | NO | PARTIAL | YES | P7D | LARGE | traversability limited |
| PLN-03 | Planning | no kinodynamic/time-parameterized trajectory | missing | nav_msgs/Path output | BLOCKER | NO | NO | YES | YES | P8A | LARGE | controller cannot directly use path |
| PLN-04 | Planning | dynamic obstacle avoidance absent | missing | static point clearance only | BLOCKER | NO | YES | YES | YES | P8C | LARGE | field blocker |
| CTRL-01 | Control | active path to controller adapter absent | missing | no /cmd_vel/PX4/MAVROS output | BLOCKER | NO | NO | YES | YES | P8A | LARGE | required before dry-run |
| CTRL-02 | Control | trajectory follower absent | missing | fake executor only | BLOCKER | NO | NO | YES | YES | P8A | LARGE | robot cannot move safely |
| CTRL-03 | Control | E-stop/watchdog/manual takeover absent | missing | no safety node | BLOCKER | NO | NO | YES | YES | P8A/P8C | MEDIUM | safety critical |
| CTRL-04 | Control | execution feedback/action interface absent | missing | no goal ack feedback | HIGH | NO | NO | YES | YES | P8A | MEDIUM | lifecycle needed |
| DEP-01 | Deployment | Jetson real hardware not validated | partial | P6F PASS_PARTIAL no hardware | HIGH | NO | YES | YES | YES | P7B/P8 | MEDIUM | hardware gap |
| DEP-02 | Deployment | process supervision/service not finalized | scripts only | launch scripts | MEDIUM | NO | PARTIAL | YES | YES | P8C | MEDIUM | systemd/docker needed |
| DEP-03 | Deployment | CPU/GPU/thermal/network DDS not field tested | missing | host only | MEDIUM | NO | YES | YES | YES | P8C | MEDIUM | long-run acceptance |
| ACC-01 | Acceptance | repeatable real dataset inadequate | partial | 11.6s bags, no TF | BLOCKER | YES | YES | YES | YES | P7A | SMALL | get proper bag first |
| ACC-02 | Acceptance | ground truth/collision criteria absent | missing | no field truth | HIGH | NO | NO | YES | YES | P8C | MEDIUM | needed for final acceptance |
