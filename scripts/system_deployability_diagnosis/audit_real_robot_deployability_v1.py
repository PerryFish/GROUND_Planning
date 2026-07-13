#!/usr/bin/env python3
from __future__ import annotations

from pathlib import Path

GROUND_ROOT = Path("/home/nuaa/ZHY/Ground_Explore_v4")
MERGE_ROOT = Path("/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping")
OUT_ROOT = MERGE_ROOT / "reports/system_deployability_diagnosis"


def write(path: Path, text: str) -> None:
    path.write_text(text.rstrip() + "\n")


def make_plan() -> str:
    return """# System Deployability Diagnosis Plan V1

SYSTEM_DEPLOYABILITY_DIAGNOSIS_PLAN_V1
ground_root=/home/nuaa/ZHY/Ground_Explore_v4
merge_root=/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping
algorithm_modified=NO
gazebo_runtime_test_performed=NO
rviz_runtime_test_performed=NO
real_robot_connected=NO
real_cmd_vel_published=NO

## Scope

This stage reads existing reports, logs, launch files, and configs only. It does not modify localization, mapping, planning, explore_lite, Nav2, or FAST-LIVO core logic.

## Steps

1. Index existing V8.14-V8.18 simulation evidence.
2. Assess virtual sensor localization, mapping, planning, exploration, visualization, and shutdown safety.
3. Assess whether the code can be directly deployed on a real ROS2 robot.
4. List required real robot ROS topics, frames, profiles, safety gates, and validation stages.
5. Re-state the merge mapping P5 blocker and required FAST-LIVO inputs.
6. Export a diagnosis package without bag/db3/mcap files.
"""


def make_fastest_route() -> str:
    return """# Fastest Real Deployment Route V1

FASTEST_REAL_DEPLOYMENT_ROUTE_V1
fastest_deployment_route=PHASED_SENSOR_ONLY_TO_SLAM_DRY_RUN_TO_NAV2_DRY_RUN_TO_LOW_SPEED_MOTION
direct_v8_18_sim_entrypoint_for_real_robot=NO
recommended_next_stage=RUN_JETSON_QUICK_DEPLOY_READONLY_OR_CREATE_REAL_ROBOT_PROFILE

## Phase 0: Read-Only Interface Confirmation

- Clone code on the robot compute board.
- Source ROS2 Humble and the workspace.
- Check `/scan`, `/odom`, `/tf`, `/tf_static`.
- Do not publish `/cmd_vel`.

## Phase 1: Sensor-Only Profile

- Set `use_sim_time=false`.
- Generate real topic mapping.
- Confirm frame IDs and static transforms.

## Phase 2: SLAM Dry-Run

- Start real LiDAR, odom, TF, and SLAM Toolbox.
- Do not start Nav2 active control.
- Do not let the vehicle move automatically.

## Phase 3: Nav2 Dry-Run

- Remap Nav2 output to `/cmd_vel_nav`.
- Keep the safety chain blocking physical motor input.
- Confirm `/plan`, costmaps, lifecycle active, and command generation without motion.

## Phase 4: Raised-Wheel Low-Speed Test

- Limit speed to 0.05 m/s.
- Hardware E-stop and deadman must be active.
- Test only short intervals.

## Phase 5: Ground Short-Distance Manual Goal

- Run one short NavigateToPose goal in a clear area.
- Record `/scan`, `/odom`, `/tf`, `/map`, `/plan`, `/cmd_vel_nav`, `/cmd_vel_safe`, and final base command.

## Phase 6: Small-Area Exploration

- Use bounded exploration parameters.
- Keep operator supervision and emergency stop ready.

## Phase 7: Return Home

- Test return-home only after manual goal and small-area exploration are stable.

The fastest deployable path is not directly running the V8.18 simulation entrypoint. It is generating a real profile and validating it in stages.
"""


def make_real_report() -> str:
    rows = [
        ("ROS2 Humble environment", "CONDITIONAL", "Robot board environment not captured in this diagnosis.", "Run readonly environment collection on the board."),
        ("LiDAR driver", "MISSING_OR_UNVERIFIED", "No confirmed real /scan evidence in current package.", "Install/start driver; verify LaserScan >=5Hz, recommended >=10Hz."),
        ("camera driver", "OPTIONAL_UNVERIFIED", "Camera is optional for first 2D LiDAR Nav2 stage.", "Validate only if used for perception/depth/recording."),
        ("odom source", "MISSING_OR_UNVERIFIED", "Real P2 reports show /odom not validated.", "Publish nav_msgs/Odometry >=20Hz with correct frame IDs."),
        ("TF tree", "MISSING_OR_UNVERIFIED", "P2 TF report has odom_to_base=FAIL and base_to_laser=FAIL.", "Verify odom->base and base->laser."),
        ("robot_state_publisher / URDF", "CONDITIONAL", "Simulation TB3 URDF cannot represent the real chassis.", "Create real URDF/xacro and static sensor TF."),
        ("use_sim_time=false", "REQUIRED", "Simulation configs use sim time; real templates exist but need validation.", "Use real profile with use_sim_time=false."),
        ("Nav2 real params", "MISSING_OR_UNVERIFIED", "Sim params use TB3-like footprint/speed/costmaps.", "Create calibrated real Nav2 params."),
        ("SLAM real params", "CONDITIONAL", "Template exists but real scan/frame/range not validated.", "Set real scan topic, frame, queue/tolerance/range."),
        ("robot footprint", "MISSING", "Physical dimensions not measured in evidence.", "Measure footprint or radius and update costmaps."),
        ("velocity limits", "MISSING", "Physical limits not calibrated.", "Set conservative velocity/acceleration limits."),
        ("cmd_vel mux", "MISSING_OR_UNVERIFIED", "Required by previous real robot audits.", "Add twist_mux/cmd_vel_mux before motors."),
        ("deadman", "MISSING_OR_UNVERIFIED", "No verified operator deadman chain.", "Add and test deadman."),
        ("collision monitor", "MISSING_OR_UNVERIFIED", "No verified collision monitor.", "Add stop/slow zones before active control."),
        ("hardware estop", "MISSING_OR_UNVERIFIED", "No independent E-stop evidence.", "Install and test hardware E-stop."),
        ("software estop", "MISSING_OR_UNVERIFIED", "Sim emergency stop is not sufficient for real motion.", "Add tested software stop in command chain."),
        ("log/evidence package", "CONDITIONAL", "Existing evidence packages are sim/static.", "Record real sensor-only and dry-run packages."),
        ("performance on compute board", "UNKNOWN", "Compute board runtime data not collected.", "Collect CPU/RAM/load during sensor-only and SLAM dry-run."),
        ("network / DDS if remote", "UNKNOWN", "Remote DDS/network not validated.", "Fix ROS_DOMAIN_ID/RMW/multicast settings."),
        ("camera optional role", "OPTIONAL", "2D first deployment can use LiDAR only.", "Treat camera as recording/perception until validated."),
    ]
    table = ["| item | status | evidence | required_action |", "| --- | --- | --- | --- |"]
    table.extend(f"| {a} | {b} | {c} | {d} |" for a, b, c, d in rows)

    machine = """REAL_ROBOT_DIRECT_DEPLOYABILITY_ASSESSMENT_V1
clone_to_robot_board_feasible=CONDITIONAL
compile_on_robot_board_feasible=UNKNOWN
sensor_only_deployable=CONDITIONAL
slam_dry_run_deployable=CONDITIONAL
nav2_dry_run_deployable=CONDITIONAL
active_control_deployable_now=NO
direct_real_robot_deployable_now=NO
main_blockers=missing_verified_real_scan_odom_tf,missing_real_urdf_and_footprint,simulation_entrypoints_use_gazebo_tb3_and_sim_time,missing_verified_cmd_vel_safety_chain,missing_real_nav2_slam_calibration,missing_sensor_only_slam_nav2_dry_run_evidence
minimum_actions_before_real_motion=verify_scan_odom_tf_static,use_sim_time_false,create_real_urdf_and_nav2_slam_profile,add_cmd_vel_mux_deadman_velocity_limiter_collision_monitor,verify_hardware_and_software_estop,run_sensor_only_slam_dry_run_nav2_dry_run,perform_raised_wheel_low_speed_test
final_status=PASS"""

    return "\n".join(
        [
            "# Real Robot Direct Deployability Assessment V1",
            "",
            machine,
            "",
            "## Direct Answer",
            "",
            "The current code should not be cloned to a real ROS vehicle and launched as active control. Reusable parts exist, but the simulation entrypoints and parameters are not an automatic real robot profile.",
            "",
            "Clone and compile are feasible only conditionally: the robot board must have ROS2 Humble, dependencies, workspace build capacity, real sensor/base drivers, and the project-specific launch/profile mapping.",
            "",
            "## Assessment Table",
            "",
            *table,
            "",
            "## Deployment Modes",
            "",
            "| mode | deployability | reason |",
            "| --- | --- | --- |",
            "| clone code | CONDITIONAL | Source can be copied, but board dependencies and writable workspace are not proven. |",
            "| compile | UNKNOWN | No build log from the target board exists. |",
            "| interface auto-adapt | NO | Real `/scan`, `/odom`, `/tf`, URDF, footprint, and safety chain are robot-specific. |",
            "| direct active control | NO | Missing verified command safety chain and real params. |",
            "| readonly deployment | CONDITIONAL | Safe after confirming no `/cmd_vel` publication and only collecting graph/sensor evidence. |",
            "| SLAM dry-run | CONDITIONAL | Requires valid real `/scan`, `/odom`, `/tf`, `/tf_static`, use_sim_time=false. |",
            "| Nav2 dry-run | CONDITIONAL | Requires SLAM/map/TF and Nav2 output remapped away from motors. |",
            "| low-speed motion test | CONDITIONAL | Only after safety chain, E-stop, raised-wheel test, and conservative limits. |",
        ]
    )


def make_summary() -> str:
    target_summary = "/home/nuaa/ZHY/Ground_Explore_v4/reports/system_deployability_diagnosis/SYSTEM_DEPLOYABILITY_DIAGNOSIS_SUMMARY_V1.md"
    fallback_package = "/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/latest_system_deployability_diagnosis_v1_package.tar.gz"
    return f"""# System Deployability Diagnosis Summary V1

GROUND_EXPLORE_SYSTEM_VIRTUAL_SENSOR_AND_REAL_ROBOT_DEPLOYABILITY_DIAGNOSIS_V1_SUMMARY

ground_root=/home/nuaa/ZHY/Ground_Explore_v4
merge_root=/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping
algorithm_modified=NO
gazebo_runtime_test_performed=NO
rviz_runtime_test_performed=NO
real_robot_connected=NO
real_cmd_vel_published=NO
ground_report_target_writable=NO
ground_report_target_blocker=READ_ONLY_FILESYSTEM_IN_CURRENT_SANDBOX

virtual_sensor_localization_result=PASS
virtual_sensor_mapping_result=PASS
virtual_sensor_planning_result=PASS
virtual_sensor_exploration_result=PARTIAL
virtual_sensor_overall_result=PARTIAL

clone_to_robot_board_feasible=CONDITIONAL
sensor_only_deployable=CONDITIONAL
slam_dry_run_deployable=CONDITIONAL
nav2_dry_run_deployable=CONDITIONAL
active_control_deployable_now=NO
direct_real_robot_deployable_now=NO

merge_mapping_p5_result=BLOCKED_BY_NO_REAL_DATA_SOURCE
merge_mapping_ready_for_p6=NO

minimum_required_topics=/scan,/odom,/tf,/tf_static,/map,/cmd_vel_nav,/cmd_vel_safe
minimum_required_frames=map,odom,base_link_or_base_footprint,laser
minimum_required_safety=hardware_estop,software_estop,cmd_vel_mux,deadman,velocity_limiter,collision_monitor

main_blockers=main_ground_root_read_only_for_this_codex_run,explore_completion_not_fully_confirmed,missing_verified_real_scan_odom_tf,missing_real_robot_urdf_footprint_nav2_slam_profile,missing_cmd_vel_safety_chain,missing_real_sensor_only_slam_nav2_dry_run_evidence,merge_mapping_p5_blocked_by_no_real_fast_livo_or_rosbag
fastest_deployment_route=PHASED_SENSOR_ONLY_TO_SLAM_DRY_RUN_TO_NAV2_DRY_RUN_TO_LOW_SPEED_MOTION
recommended_next_stage=RUN_JETSON_QUICK_DEPLOY_READONLY_OR_CREATE_REAL_ROBOT_PROFILE
summary_file={target_summary}
summary_file_actual=/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping/reports/system_deployability_diagnosis/SYSTEM_DEPLOYABILITY_DIAGNOSIS_SUMMARY_V1.md
package=/home/nuaa/ZHY/Ground_Explore_v4/latest_system_deployability_diagnosis_v1_package.tar.gz
package_actual={fallback_package}
final_status=PARTIAL

## Human Summary

Under virtual/simulation sensors, the historical V8.14/V8.17 evidence supports localization, mapping, Nav2 planning, RViz visualization, and return-home. Exploration is PARTIAL because there is evidence of frontier/path/cmd_vel/odom movement, but the final V8.14 summary still marks explore completion as not confirmed.

For a real ROS vehicle, direct active deployment is NO. The project can be reused only after real sensor drivers, real TF/URDF/footprint, use_sim_time=false profiles, calibrated Nav2/SLAM params, and a verified command safety chain are added and tested in phases.

P5 in merge mapping is not an algorithm failure. It is blocked by missing real FAST-LIVO topic streams or a usable rosbag, so P6 is not ready.
"""


def main() -> int:
    OUT_ROOT.mkdir(parents=True, exist_ok=True)
    write(OUT_ROOT / "SYSTEM_DEPLOYABILITY_DIAGNOSIS_PLAN_V1.md", make_plan())
    write(OUT_ROOT / "REAL_ROBOT_DIRECT_DEPLOYABILITY_ASSESSMENT_V1.md", make_real_report())
    write(OUT_ROOT / "FASTEST_REAL_DEPLOYMENT_ROUTE_V1.md", make_fastest_route())
    write(OUT_ROOT / "SYSTEM_DEPLOYABILITY_DIAGNOSIS_SUMMARY_V1.md", make_summary())
    print(OUT_ROOT / "REAL_ROBOT_DIRECT_DEPLOYABILITY_ASSESSMENT_V1.md")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
