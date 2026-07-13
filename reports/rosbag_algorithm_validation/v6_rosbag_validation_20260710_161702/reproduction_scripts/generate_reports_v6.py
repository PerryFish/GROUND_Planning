#!/usr/bin/env python3
import csv
import json
import pathlib
import sys


ROOT = pathlib.Path("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping")
REPORT_DIR = pathlib.Path("/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/rosbag_algorithm_validation/v6_rosbag_validation_20260710_161702")
BAG = ROOT / "rosbag2_2026_06_26-11_03_11"


def read(path, default=""):
    p = REPORT_DIR / path
    return p.read_text(errors="ignore") if p.exists() else default


def rows(path):
    p = REPORT_DIR / path
    if not p.exists():
        return []
    with p.open() as f:
        return list(csv.DictReader(f))


def write(name, text):
    (REPORT_DIR / name).write_text(text.strip() + "\n")


inv = {r["topic"]: r for r in rows("01_topic_inventory.csv")}
rates = {r["topic"]: r for r in rows("01_topic_rate_and_gap_statistics.csv")}
loc = json.loads(read("04_localization_metrics.json", "{}"))
classification = {}
for line in read("01_bag_classification.txt").splitlines():
    if "=" in line:
        k, v = line.split("=", 1)
        classification[k] = v

bag_info = read("01_rosbag_info.txt")
full_play = read("logs/full_bag_play_probe.log")
known_play = read("logs/known_topic_bag_play.log")
launch_log = read("logs/readonly_adapter_launch.log")
env_refs = read("evidence/00_key_package_check.txt")
git_status = read("00_git_status.txt")
colcon_status = read("evidence/03_colcon_status.env")

topic_lines = "\n".join(
    f"| {t} | {inv[t]['type']} | {inv[t]['message_count']} | {rates.get(t,{}).get('avg_frequency_hz','')} | {rates.get(t,{}).get('timestamp_reverse_count','')} |"
    for t in sorted(inv)
)

write("00_environment_and_repo_audit.md", f"""
# V6-P0-BASELINE-AUDIT

status: PASS_WITH_WARNINGS

## Project

- root: `{ROOT}`
- actual colcon workspace: `{ROOT}/merge_mapping_ws`
- actual src directory: `{ROOT}/merge_mapping_ws/src`
- V6 packages found: `bimodal_map_adapter`, `ground_mapping_bridge`, `ground_3d_projection`, `localization_status_monitor`, `merge_mapping_bringup`, `p3_nav2_action_shadow`, `p4_nav2_shadow_clients`, `p2_synthetic_fast_livo_source`
- FAST-LIVO package in V6: NOT_FOUND
- GNSS_ROS2 package in V6: NOT_FOUND
- current validation did not use `p2_synthetic_fast_livo_source`

## Git

```text
{git_status[:6000]}
```

## Environment Notes

- Ubuntu/ROS evidence: `00_environment.txt`
- Current shell initially had unrelated overlay `/home/nuaa/ZHY/A_DWA/install`; validation build used an isolated report install base.
- `livox_ros_driver2` package/interface is not installed in the active ROS environment.
- ROS CLI graph introspection is limited by current sandbox socket permissions (`PermissionError: Operation not permitted` and Fast DDS `getifaddrs` errors).

## Evidence

- `00_project_tree.txt`
- `00_environment.txt`
- `00_source_hashes.sha256`
- `evidence/00_v6_src_hashes.sha256`
- `evidence/00_package_candidates.csv`
""")

write("01_rosbag_audit.md", f"""
# V6-P1-ROSBAG-AUDIT

status: PASS_WITH_WARNINGS

## Bag

- path: `{BAG}`
- readable: YES
- storage_id: sqlite3
- duration_sec: 412.361266549
- total_message_count: 114603
- size: 27.6 GiB
- start: Jun 26 2026 11:03:12.162757363
- end: Jun 26 2026 11:10:04.524023912

## Topic Inventory

| topic | type | count | avg_hz | timestamp_reverse_count |
|---|---:|---:|---:|---:|
{topic_lines}

## Classification

```text
{read('01_bag_classification.txt')}
```

Reason: the bag contains `/livox/lidar` and `/livox/imu`, but does not contain `/aft_mapped_to_init`, `/cloud_registered`, `/Laser_map`, `/tf`, `/tf_static`, `/odom`, `/path`, or `/map_status`.

`/localization/pose` is present as `geometry_msgs/msg/PoseStamped`, frame `camera_init`, but it is not the adapter's configured native odometry input.

## Warnings

- `livox_ros_driver2/msg/CustomMsg` is recorded but the package is not installed, so full raw replay logs warn that `/livox/lidar` is ignored.
- No timestamp reversals were found.
- `/localization/pose` has 316 gaps over 5x median period; see P4.

## Evidence

- `01_rosbag_info.txt`
- `01_metadata_original.yaml`
- `01_bag_files.sha256`
- `01_topic_inventory.csv`
- `01_topic_rate_and_gap_statistics.csv`
- `01_message_samples.csv`
- `01_frame_id_samples.csv`
""")

write("02_topic_and_node_contract.md", f"""
# V6-P2-CONTRACT-AUDIT

status: PASS_WITH_WARNINGS

## Actual V6 Runtime Contract

| node/package | inputs | outputs | notes |
|---|---|---|---|
| `bimodal_map_adapter/map3d_adapter_node` | `/cloud_registered`, `/Laser_map`, `/aft_mapped_to_init`, `/path`, `/map_status`, `/planning/esdf_map` | `/bimodal/map_3d/local_registered`, `/bimodal/map_3d/pointcloud`, `/bimodal/map_3d/occupied`, `/bimodal/map_3d/status`, `/bimodal/localization/pose` | `/map_status` callback only updates status; map output is driven by cloud callbacks. |
| `ground_mapping_bridge/ground_tf_bridge_node` | `/aft_mapped_to_init` as `nav_msgs/msg/Odometry` | `/ground/odom`, `/odom`, TF | hard type contract does not match bag `/localization/pose`. |
| `ground_3d_projection/ground_3d_projection_node` | `/bimodal/map_3d/local_registered`, `/bimodal/map_3d/pointcloud`, `/ground/odom` | `/map`, `/ground/map_2d`, `/ground/projection_status` | blocked when adapter/odom absent. |
| `localization_status_monitor` | `/ground/odom`, `/aft_mapped_to_init`, `/map_status`, `/gnss/anomaly` | diagnostics and `explore/resume` | monitor only. |

## FAST-LIVO Contract

V6 contains topic contract config for FAST-LIVO output, but does not contain a FAST-LIVO package or launch capable of consuming `/livox/lidar` raw `CustomMsg`.

`/aft_mapped_to_init` expected by V6 adapter/bridge: `nav_msgs/msg/Odometry`.

Bag actual available pose-like topic: `/localization/pose` as `geometry_msgs/msg/PoseStamped`.

## map_status

`/map_status` is subscribed by adapter and localization monitor. Source review shows it is a status/diagnostic input, not a hard gate for cloud forwarding. Missing `/map_status` alone would be `PASS_WITH_WARNINGS`, but this bag also lacks the required cloud and odometry inputs.

## TF Ownership

Bag has no `/tf` or `/tf_static`. V6 bridge would own:

- canonical `bimodal/map -> ground/odom -> ground/base_link -> ground/base_footprint`
- compatibility `map -> odom -> base_link -> base_footprint`

It can only publish dynamic odom TF after receiving `/aft_mapped_to_init`.

## Evidence

- `evidence/02_v6_contract_grep.txt`
- `evidence/02_bimodal_map_adapter_source_excerpt.py`
- `evidence/02_ground_tf_bridge_source_excerpt.py`
- `evidence/02_ground_3d_projection_source_excerpt.py`
""")

write("02_subscription_publication_matrix.csv", """node,package,input_topic,input_type,input_qos,output_topic,output_type,frame,use_sim_time_support,dependency
map3d_adapter_node,bimodal_map_adapter,/cloud_registered,sensor_msgs/msg/PointCloud2,depth10,/bimodal/map_3d/local_registered,sensor_msgs/msg/PointCloud2,bimodal/map,implicit ROS param,hard for local cloud
map3d_adapter_node,bimodal_map_adapter,/Laser_map,sensor_msgs/msg/PointCloud2,depth10,/bimodal/map_3d/pointcloud,sensor_msgs/msg/PointCloud2,bimodal/map,implicit ROS param,hard for global cloud
map3d_adapter_node,bimodal_map_adapter,/aft_mapped_to_init,nav_msgs/msg/Odometry,depth10,/bimodal/localization/pose,geometry_msgs/msg/PoseStamped,bimodal/map,implicit ROS param,hard for pose
ground_tf_bridge_node,ground_mapping_bridge,/aft_mapped_to_init,nav_msgs/msg/Odometry,depth10,/ground/odom; /odom,nav_msgs/msg/Odometry,ground/odom; odom,implicit ROS param,hard
ground_3d_projection_node,ground_3d_projection,/bimodal/map_3d/pointcloud,sensor_msgs/msg/PointCloud2,depth10,/map; /ground/map_2d,nav_msgs/msg/OccupancyGrid,map,implicit ROS param,hard
""")
write("02_topic_remap_matrix.csv", """source,configured_topic,bag_topic,status
FAST_LIVO_LOCAL_CLOUD,/cloud_registered,,ABSENT_IN_BAG
FAST_LIVO_GLOBAL_MAP,/Laser_map,,ABSENT_IN_BAG
FAST_LIVO_ODOM,/aft_mapped_to_init,,ABSENT_IN_BAG
RECORDED_POSE,/localization/pose,/localization/pose,TYPE_POSESTAMP_NOT_NATIVE_ODOM
""")
write("02_frame_contract.md", """# Frame Contract

status: BLOCKED_BY_MISSING_FAST_LIVO_OUTPUT

Bag sampled `/localization/pose` frame is `camera_init`. V6 adapter canonical frame is `bimodal/map`; bridge compatibility frames are `map`, `odom`, `base_link`, `base_footprint`. No bag TF exists to close these frames, and no validation-only static TF was added because no V6 calibration/extrinsic evidence justified it.
""")
write("02_tf_publish_ownership.csv", """transform,parent,child,source,status
canonical_map_to_odom,bimodal/map,ground/odom,ground_tf_bridge_node,WOULD_PUBLISH_AFTER_NATIVE_ODOM
canonical_odom_to_base,ground/odom,ground/base_link,ground_tf_bridge_node,WOULD_PUBLISH_AFTER_NATIVE_ODOM
compat_map_to_odom,map,odom,ground_tf_bridge_node,WOULD_PUBLISH_AFTER_NATIVE_ODOM
compat_odom_to_base,odom,base_link,ground_tf_bridge_node,WOULD_PUBLISH_AFTER_NATIVE_ODOM
bag_tf,ANY,ANY,rosbag,ABSENT
""")
write("02_map_status_dependency_analysis.md", """# map_status Dependency

status: PASS_WITH_WARNINGS

`map3d_adapter_node.map_status_cb()` only stores status and publishes diagnostics. Cloud output callbacks do not require `/map_status`. Missing `/map_status` is therefore not the primary blocker.
""")
write("02_use_sim_time_support.md", """# use_sim_time

status: PASS_WITH_WARNINGS

V6 Python nodes rely on standard ROS 2 parameters and accept `use_sim_time` through launch parameter injection. Existing V6 launch defaults are mixed (`false` in several validation launch files), so this validation explicitly passed `use_sim_time:=true` during replay probes. No FAST-LIVO node exists in V6 to audit for sim-time support.
""")

write("03_build_and_launch_preparation.md", f"""
# V6-P3-BUILD-AND-LAUNCH-PREP

status: PASS

## Build

- workspace: `{ROOT}/merge_mapping_ws`
- command: `colcon --log-base "$REPORT_DIR/colcon_log" build --build-base "$REPORT_DIR/colcon_build" --install-base "$REPORT_DIR/colcon_install" --symlink-install --event-handlers console_direct+`
- result: {colcon_status.strip()}
- packages finished: 8

## Runtime Environment

```bash
source /opt/ros/humble/setup.bash
source "{REPORT_DIR}/colcon_install/setup.bash"
export ROS_DOMAIN_ID=186
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="{REPORT_DIR}/logs/ros_logs"
```

## Validation Entrypoints

Existing V6 launch files include readonly and planner-only guards that reject `publish_cmd_vel:=true`. This run used `ground_mapping_bridge_readonly.launch.py` and did not start controller, BT navigator, velocity smoother, collision monitor output chain, real base driver, or explore execution.

## Evidence

- `03_colcon_build.log`
- `03_package_build_status.csv`
- `evidence/03_pkg_executables.txt`
- `reproduction_scripts/run_readonly_replay_probe.sh`
""")
write("03_runtime_environment.sh", f"""source /opt/ros/humble/setup.bash
source "{REPORT_DIR}/colcon_install/setup.bash"
export ROS_DOMAIN_ID=186
export RMW_IMPLEMENTATION=rmw_fastrtps_cpp
export ROS_LOCALHOST_ONLY=1
export ROS_LOG_DIR="{REPORT_DIR}/logs/ros_logs"
""")
write("03_validation_launch_inventory.md", """# Validation Launch Inventory

- `ground_mapping_bridge_readonly.launch.py`: readonly adapter/bridge/projection/status monitor.
- `p4_nav2_planner_only_shadow.launch.py`: guarded planner-only shadow, not executed because P5/P6 blocked.
- `p5_rosbag_replay_adapter_planner_validation.launch.py`: guarded against synthetic/controller/BT navigator, not executed to planner because map/TF unavailable.
""")

write("04_localization_validation.md", f"""
# V6-P4-LOCALIZATION-VALIDATION

status: PARTIAL

## Source

The bag does not contain recorded FAST-LIVO native odometry `/aft_mapped_to_init`. It does contain `/localization/pose` as `geometry_msgs/msg/PoseStamped`, frame `camera_init`. V6 has no FAST-LIVO runtime package and no `livox_ros_driver2` interface package, so raw reprocess was blocked.

## Metrics

- message_count: {loc.get('message_count')}
- avg_rate_hz: {loc.get('avg_rate_hz'):.3f}
- timestamp_reverse_count: {loc.get('timestamp_reverse_count')}
- invalid_value_count: {loc.get('invalid_value_count')}
- frame_id: `{loc.get('frame_id')}`
- frame_id_changes: {loc.get('frame_id_changes')}
- total_path_length_m: {loc.get('total_path_length_m'):.3f}
- net_displacement_m: {loc.get('net_displacement_m'):.3f}
- max_position_jump_m: {loc.get('max_position_jump_m'):.3f}
- max_yaw_jump_rad: {loc.get('max_yaw_jump_rad'):.3f}

## Judgment

`/localization/pose` is continuous, finite, and frame-stable, but it has very large position jumps up to about 153 m and is not the V6 adapter's expected odometry type/topic. It is insufficient to prove FAST-LIVO localization validity for the V6 mapping chain.

## Evidence

- `04_localization_metrics.json`
- `04_localization_samples.csv`
- `04_localization_jump_events.csv`
- `04_localization_timestamp_gaps.csv`
""")
write("04_trajectory_comparison.csv", "source_a,source_b,status\n/localization/pose,/aft_mapped_to_init,INSUFFICIENT_EVIDENCE_NATIVE_ODOM_ABSENT\n")
write("04_localization_runtime.log", known_play)

write("05_mapping_and_adapter_validation.md", f"""
# V6-P5-REAL-ROSBAG-MAPPING-ADAPTER

status: BLOCKED

## FAST-LIVO 3D Outputs

- `/cloud_registered`: absent from bag
- `/Laser_map`: absent from bag
- `/aft_mapped_to_init`: absent from bag
- V6 FAST-LIVO runtime: not found
- `livox_ros_driver2` interface: not installed

## Adapter Runtime Probe

The readonly adapter launch started and logged its contract. It subscribes to `/cloud_registered`, `/Laser_map`, `/aft_mapped_to_init`, `/path`, `/map_status`, and `/planning/esdf_map`. The selected bag provides none of the required cloud/odom topics, so adapter output cannot be produced from real data.

Full bag play warning:

```text
{full_play[:2000]}
```

## Judgment

The current adapter can consume FAST-LIVO output topics by contract, but this specific bag does not contain those outputs and V6 cannot reprocess raw Livox data in the current environment. No synthetic pointcloud or fake odometry was used.

## Evidence

- `05_pointcloud_topic_metrics.csv`
- `05_ground_odom_metrics.json`
- `logs/readonly_adapter_launch.log`
- `logs/full_bag_play_probe.log`
""")

write("06_2d_projection_validation.md", """
# V6-P6-2D-PROJECTION-TF-CLOSURE

status: BLOCKED

`ground_3d_projection_node` requires `/bimodal/map_3d/local_registered`, `/bimodal/map_3d/pointcloud`, and `/ground/odom`. These were not produced because P5 was blocked. Therefore no valid `/map` or `/ground/map_2d` OccupancyGrid exists from this real bag.

No OccupancyGrid was evaluated for free/occupied/unknown ratios, connected free space, or projection consistency.

Evidence: `06_occupancy_grid_metrics.csv`, `06_map_statistics.json`, `logs/readonly_adapter_launch.log`.
""")
write("06_tf_closure_validation.md", """
# TF Closure Validation

status: BLOCKED

Bag has no `/tf` or `/tf_static`. V6 bridge can publish map/odom/base transforms only after native `/aft_mapped_to_init` odometry arrives. Since that topic is absent and no FAST-LIVO reprocess was available, Nav2 global frame to robot base frame was not closed.

No validation-only static TF was added because there was no V6 calibration evidence proving the missing transforms.
""")

write("07_nav2_planner_shadow_validation.md", """
# V6-P7-NAV2-PLANNER-ONLY-REAL-REPLAY

status: BLOCKED

P7 was not executed because P5 and P6 did not reach PASS/PASS_WITH_WARNINGS. There is no valid 2D map, no closed global-to-base TF chain, and no ground odometry output from the real bag.

Safety result: no controller_server, real BT navigator, velocity smoother, collision monitor control chain, or real base driver was started. Command velocity monitor remains `nonzero_cmd_vel_count=0` by non-execution and launch guard.
""")

write("08_exploration_shadow_validation.md", """
# V6-P8-EXPLORE-SHADOW-REAL-REPLAY

status: BLOCKED

Explore shadow was not executed because planner-only validation was blocked and no valid OccupancyGrid/frontier boundary from the real rosbag exists. This is not an explore_lite algorithm failure; it is insufficient upstream map/TF evidence.

`real_exploration_closed_loop=NOT_RUN`.
""")

write("09_qos_compatibility_audit.md", f"""
# QoS Compatibility Audit

status: PASS_WITH_WARNINGS

## Bag QoS

- `/livox/lidar`, `/livox/imu`, `/usb_cam/left/image_raw`, `/localization/pose`: metadata reliability value `1` (best effort in ROS 2 enum terms).
- GNSS topics: metadata reliability value `2` (reliable in ROS 2 enum terms).
- No `/tf`, `/tf_static`, `/map`, `/odom`, `/cloud_registered`, `/Laser_map`, `/aft_mapped_to_init` QoS exists in bag metadata because those topics are absent.

## Runtime

No QoS override was applied. The blocker is topic/type absence plus missing Livox interface, not a demonstrated QoS mismatch. If a future FAST-LIVO output bag is used, sensor-data QoS should be checked for PointCloud2 and transient local durability for map if applicable.

qos_override_required=NO
""")
write("09_qos_publishers_subscribers.csv", """topic,bag_qos,subscriber_qos,status
/livox/lidar,best_effort,FAST_LIVO_NOT_AVAILABLE,BLOCKED
/livox/imu,best_effort,FAST_LIVO_NOT_AVAILABLE,BLOCKED
/cloud_registered,ABSENT,adapter_depth10,BLOCKED_TOPIC_ABSENT
/Laser_map,ABSENT,adapter_depth10,BLOCKED_TOPIC_ABSENT
/aft_mapped_to_init,ABSENT,adapter_bridge_depth10,BLOCKED_TOPIC_ABSENT
""")
write("09_qos_override.yaml", "# No QoS override used in this validation.\n")
write("09_qos_before_after_metrics.csv", "metric,before,after,status\nqos_override_required,NO,NOT_APPLIED,NOT_APPLICABLE\n")

write("10_reproducibility_comparison.md", """
# Reproducibility Comparison

status: NOT_RUN

Core chain rerun was not meaningful because the first real-data chain was blocked before adapter outputs, 2D map, TF closure, and planner. Static bag/sqlite analysis is deterministic and stored in CSV/JSON. Runtime probe was executed once after fixing ROS log path; it consistently showed the bag opens, `/livox/lidar` is ignored due missing `livox_ros_driver2`, and V6 readonly nodes log their input contract.

No high-rate replay was used as proof.
""")

write("11_final_algorithm_effectiveness_assessment.md", f"""
# Final Algorithm Effectiveness Assessment

## Execution Summary

overall_result: BLOCKED_BY_FAST_LIVO_INPUT_CONTRACT

The specified real rosbag is readable and contains raw sensor data plus `/localization/pose`, but it does not contain the FAST-LIVO output topics required by the V6 adapter (`/aft_mapped_to_init`, `/cloud_registered`, `/Laser_map`). V6 also does not include a FAST-LIVO package or `livox_ros_driver2` interface needed to reprocess the raw Livox bag. Therefore the validation is blocked at the transition from raw bag to V6 mapping adapter.

## Stage Results

| stage | result |
|---|---|
| P0 environment/repo audit | PASS_WITH_WARNINGS |
| P1 rosbag audit | PASS_WITH_WARNINGS |
| P2 contract audit | PASS_WITH_WARNINGS |
| P3 build | PASS |
| P4 localization | PARTIAL |
| P5 3D mapping | BLOCKED |
| P5 adapter | BLOCKED |
| P5 ground odom | BLOCKED |
| P6 2D projection | BLOCKED |
| P6 TF closure | BLOCKED |
| P7 planner-only | BLOCKED |
| P8 explore shadow | BLOCKED |
| QoS | PASS_WITH_WARNINGS |
| Reproducibility | NOT_RUN |

## Direct Answers

1. rosbag complete/readable/time: YES, sqlite3, 412.361 s, 114603 messages, no timestamp reversals.
2. bag type: RAW_SENSOR_BAG. It has `/livox/lidar` and `/livox/imu`; it lacks recorded FAST-LIVO 3D/odom outputs.
3. FAST-LIVO localization output: native `/aft_mapped_to_init` absent. `/localization/pose` is continuous and finite but has large jumps and is not the V6 native odom input.
4. 3D pointcloud map: `/cloud_registered` and `/Laser_map` absent; no real 3D map can be proven.
5. adapter consumption: adapter contract is clear, but it cannot consume this bag because required topics are absent.
6. ground odom and 2D map: not produced from this bag.
7. TF closure: not closed; bag has no TF and bridge lacks native odom input.
8. Nav2 planner-only: not run because map/TF prerequisites failed.
9. explore_lite frontier/goal: not run because no valid real replay map/frontier exists.
10. offline replay proves bag readability and V6 package build/contract only; it does not prove mapping, planning, exploration, controller execution, or real vehicle closed loop.

## Safety

- synthetic_source_used=NO
- gazebo_used=NO
- real_vehicle_connected=NO
- real_vehicle_motion_test=NOT_RUN
- real_closed_loop_validation=NOT_RUN
- real_exploration_closed_loop=NOT_RUN
- git_push_performed=NO
- files_deleted=NO

## Main Blockers

- Missing `livox_ros_driver2` type support prevents raw `/livox/lidar` replay/reprocess.
- V6 contains no FAST-LIVO runtime package/launch.
- The bag lacks recorded FAST-LIVO outputs `/aft_mapped_to_init`, `/cloud_registered`, `/Laser_map`.
- Current execution sandbox restricts ROS graph socket/DDS introspection; this is secondary to the input-contract blocker.

## Next Minimal Fix

Provide either:

1. a FAST-LIVO output bag containing `/aft_mapped_to_init`, `/cloud_registered`, `/Laser_map` with matching frames and QoS, or
2. the V6 FAST-LIVO and `livox_ros_driver2` packages/config/extrinsics required to reprocess `/livox/lidar` and `/livox/imu`.

Then rerun P4-P8 with the same validation scripts and no synthetic sources.

## Evidence Index

See CSV/JSON/log files in this report directory, especially `01_topic_inventory.csv`, `04_localization_metrics.json`, `05_pointcloud_topic_metrics.csv`, `06_map_statistics.json`, and `logs/readonly_adapter_launch.log`.
""")


summary = {
    "bag_readable": "YES",
    "bag_storage_id": "sqlite3",
    "bag_classification": classification.get("bag_classification", "RAW_SENSOR_BAG"),
    "bag_duration_sec": "412.361266549",
    "bag_total_message_count": "114603",
    "primary_validation_mode": "raw_reprocess_required_but_blocked_missing_fast_livo_and_livox_type",
    "raw_reprocess_performed": "NO",
    "recorded_output_validation_performed": "NO",
    "dual_comparison_performed": "NO",
    "algorithm_core_modified": "NO",
    "validation_only_files_created": "YES",
    "p0_environment_audit": "PASS_WITH_WARNINGS",
    "p1_rosbag_audit": "PASS_WITH_WARNINGS",
    "p2_contract_audit": "PASS_WITH_WARNINGS",
    "p3_build_result": "PASS",
    "p4_localization_result": "PARTIAL",
    "p5_3d_mapping_result": "BLOCKED",
    "p5_adapter_result": "BLOCKED",
    "p5_ground_odom_result": "BLOCKED",
    "p6_2d_projection_result": "BLOCKED",
    "p6_tf_closure_result": "BLOCKED",
    "p7_nav2_planner_shadow_result": "BLOCKED",
    "p8_exploration_shadow_result": "BLOCKED",
    "qos_compatibility_result": "PASS_WITH_WARNINGS",
    "reproducibility_result": "NOT_RUN",
    "localization_topic": "/localization/pose",
    "localization_message_count": str(loc.get("message_count", 0)),
    "localization_rate_hz": f"{loc.get('avg_rate_hz', 0):.6f}",
    "localization_timestamp_reverse_count": str(loc.get("timestamp_reverse_count", 0)),
    "localization_invalid_value_count": str(loc.get("invalid_value_count", 0)),
    "localization_max_position_jump_m": f"{loc.get('max_position_jump_m', 0):.6f}",
    "localization_total_path_length_m": f"{loc.get('total_path_length_m', 0):.6f}",
    "map_status_present": "NO",
    "map_status_hard_dependency": "NO",
    "qos_override_required": "NO",
    "use_sim_time_consistent": "YES_FOR_VALIDATION_NODES_FAST_LIVO_NOT_AVAILABLE",
    "overall_result": "BLOCKED_BY_FAST_LIVO_INPUT_CONTRACT",
    "main_blocker": "bag_lacks_FAST_LIVO_outputs_and_V6_lacks_FAST_LIVO/livox_ros_driver2_for_raw_reprocess",
    "main_warnings": "localization_pose_large_jumps; sandbox_DDS_socket_limits; unrelated_A_DWA_overlay_initially_present",
    "limitations": "no_3d_map_no_2d_map_no_TF_closure_no_planner_no_explore_shadow_real_vehicle_not_run",
}
(REPORT_DIR / "evidence" / "final_summary_values.json").write_text(json.dumps(summary, indent=2))

