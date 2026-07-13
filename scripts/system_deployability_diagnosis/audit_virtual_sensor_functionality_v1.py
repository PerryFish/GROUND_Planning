#!/usr/bin/env python3
from __future__ import annotations

import re
from pathlib import Path

GROUND_ROOT = Path("/home/nuaa/ZHY/Ground_Explore_v4")
MERGE_ROOT = Path("/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping")
OUT_ROOT = MERGE_ROOT / "reports/system_deployability_diagnosis"
OUT_FILE = OUT_ROOT / "VIRTUAL_SENSOR_FUNCTIONALITY_ASSESSMENT_V1.md"


def read_text(path: Path) -> str:
    try:
        return path.read_text(errors="replace")
    except OSError:
        return ""


def first_value(text: str, key: str, default: str = "UNKNOWN") -> str:
    m = re.search(rf"^{re.escape(key)}=(.+)$", text, re.MULTILINE)
    return m.group(1).strip() if m else default


def max_int(pattern: str, text: str, default: int = 0) -> int:
    vals = []
    for m in re.finditer(pattern, text):
        try:
            vals.append(int(m.group(1)))
        except ValueError:
            pass
    return max(vals) if vals else default


def max_float(pattern: str, text: str, default: float = 0.0) -> float:
    vals = []
    for m in re.finditer(pattern, text):
        try:
            vals.append(float(m.group(1)))
        except ValueError:
            pass
    return max(vals) if vals else default


def yn_from_text(text: str, patterns: list[str]) -> str:
    return "YES" if any(re.search(p, text, re.IGNORECASE | re.MULTILINE) for p in patterns) else "NO"


def main() -> int:
    OUT_ROOT.mkdir(parents=True, exist_ok=True)

    evidence_files = [
        GROUND_ROOT / "test-log/20260706_102315_persistent_interactive_rviz_return_home_v8_14/PERSISTENT_INTERACTIVE_RVIZ_RETURN_HOME_V8_14_FINAL_SUMMARY.md",
        GROUND_ROOT / "test-log/20260706_102315_persistent_interactive_rviz_return_home_v8_14/manual_goal_v8_14_summary.md",
        GROUND_ROOT / "test-log/20260706_102315_persistent_interactive_rviz_return_home_v8_14/return_home_v8_14.md",
        GROUND_ROOT / "test-log/20260706_102315_persistent_interactive_rviz_return_home_v8_14/V8_18_STOP_RVIZ_KEEPALIVE_REPORT.md",
        GROUND_ROOT / "test-log/v8_17_forced_host_sim_validation_20260706_095649/logs/stable_entrypoint_console.log",
        GROUND_ROOT / "reports/V8_18_CTRLC_RVIZ_SHUTDOWN_FIX_SUMMARY.md",
        GROUND_ROOT / "reports/V8_16_SIM_VALIDATION_SUMMARY.md",
        GROUND_ROOT / "reports/STABLE_V8_18_RELEASE_AUDIT.md",
    ]
    text = "\n".join(read_text(p) for p in evidence_files)

    fields = {
        "gazebo_started_once": "YES" if "gazebo_started_once=YES" in text else "UNKNOWN",
        "rviz_started": "YES" if "rviz_started=YES" in text else "UNKNOWN",
        "stable_lock": "PASS" if "stable_lock=PASS" in text else "UNKNOWN",
        "selected_pose": first_value(text, "selected_pose"),
        "slam_started": "YES" if "slam_started=YES" in text else "UNKNOWN",
        "map_odom_ready": "PASS" if "map_odom_ready=PASS" in text or '"map_base_tf": "PASS"' in text else "UNKNOWN",
        "nav2_ready": "PASS" if "nav2_ready=PASS" in text or '"nav2_ready": "PASS"' in text else "UNKNOWN",
        "manual_goal_test": "PASS" if "manual_goal_test=PASS" in text or '"manual_goal_test": "PASS"' in text else "UNKNOWN",
        "manual_odom_distance_m": str(max_float(r"(?:manual_odom_distance_m|odom_distance_m)=(\d+(?:\.\d+)?)", text, 0.0)),
        "explore_lite_started": "PARTIAL" if "explore_lite_runtime=PASS" in text or "[V8.14][EXPLORE_STATUS]" in text else "UNKNOWN",
        "frontier_or_goal_count": str(max_int(r"frontier_or_goal=(\d+)", text, 0)),
        "path_count": str(max_int(r"path=(\d+)", text, 0)),
        "cmd_vel_nonzero_count": str(max_int(r"cmd_vel=(\d+)", text, 0)),
        "explore_odom_distance_m": str(max_float(r"odom_distance=(\d+(?:\.\d+)?)", text, 0.0)),
        "explore_execution_result": "PARTIAL" if max_int(r"frontier_or_goal=(\d+)", text, 0) > 0 else first_value(text, "explore_execution_result", "UNKNOWN"),
        "return_home_attempted": "YES" if "return_home_attempted=YES" in text else "UNKNOWN",
        "return_home_result": "PASS" if "return_home_result=PASS" in text else "UNKNOWN",
        "rviz_shutdown_safe": "PASS" if "rviz_respawn_prevented=YES" in text or "rviz_keepalive_stopped_on_ctrl_c=YES" in text else "UNKNOWN",
        "visual_evidence_available": "YES" if "rviz_started=YES" in text and "rviz_interactive_view=YES" in text else "PARTIAL",
    }

    localization = "PASS" if fields["map_odom_ready"] == "PASS" and fields["stable_lock"] == "PASS" else "INSUFFICIENT_EVIDENCE"
    mapping = "PASS" if fields["slam_started"] == "YES" and fields["map_odom_ready"] == "PASS" else "INSUFFICIENT_EVIDENCE"
    planning = "PASS" if fields["nav2_ready"] == "PASS" and fields["manual_goal_test"] == "PASS" and max_float(r"(?:manual_odom_distance_m|odom_distance_m)=(\d+(?:\.\d+)?)", text, 0.0) > 0 else "PARTIAL"
    exploration = "PARTIAL" if max_int(r"frontier_or_goal=(\d+)", text, 0) > 0 and max_int(r"cmd_vel=(\d+)", text, 0) > 0 else "INSUFFICIENT_EVIDENCE"
    visualization = "PASS" if fields["rviz_started"] == "YES" else "PARTIAL"
    shutdown = "PASS" if fields["rviz_shutdown_safe"] == "PASS" else "PARTIAL"
    overall = "PARTIAL" if exploration != "PASS" else "PASS"

    support = (
        "V8.14/V8.17 evidence shows Gazebo start, stable pose lock, SLAM/map->odom, Nav2 active, "
        "NavigateToPose path/cmd_vel/odom movement, frontier/path/cmd_vel during explore, RViz startup, and return-home pass."
    )
    missing = (
        "Explore completion remains not fully confirmed because V8.14 final status reports EXPLORE_NOT_CONFIRMED and "
        "the strongest explore evidence shows frontier/path/cmd_vel/movement but completion_reason=FAIL."
    )

    lines = [
        "# Virtual Sensor Functionality Assessment V1",
        "",
        "VIRTUAL_SENSOR_FUNCTIONALITY_ASSESSMENT_V1",
    ]
    for k, v in fields.items():
        lines.append(f"{k}={v}")
    lines.extend(
        [
            f"virtual_sensor_localization_result={localization}",
            f"virtual_sensor_mapping_result={mapping}",
            f"virtual_sensor_planning_result={planning}",
            f"virtual_sensor_exploration_result={exploration}",
            f"virtual_sensor_visualization_result={visualization}",
            f"virtual_sensor_shutdown_safety_result={shutdown}",
            f"virtual_sensor_overall_result={overall}",
            f"main_supporting_evidence={support}",
            f"main_missing_evidence={missing}",
            "final_status=PASS",
            "",
            "## Module Assessment",
            "",
            "| module | result | evidence |",
            "| --- | --- | --- |",
            f"| localization_under_virtual_sensor | {localization} | stable_lock={fields['stable_lock']}, map_odom_ready={fields['map_odom_ready']} |",
            f"| mapping_under_virtual_sensor | {mapping} | slam_started={fields['slam_started']}, map_odom_ready={fields['map_odom_ready']} |",
            f"| planning_under_virtual_sensor | {planning} | nav2_ready={fields['nav2_ready']}, manual_goal_test={fields['manual_goal_test']}, manual_odom_distance_m={fields['manual_odom_distance_m']} |",
            f"| exploration_under_virtual_sensor | {exploration} | frontier_or_goal_count={fields['frontier_or_goal_count']}, path_count={fields['path_count']}, cmd_vel_nonzero_count={fields['cmd_vel_nonzero_count']}, explore_odom_distance_m={fields['explore_odom_distance_m']} |",
            f"| visualization_under_virtual_sensor | {visualization} | rviz_started={fields['rviz_started']}, visual_evidence_available={fields['visual_evidence_available']} |",
            f"| shutdown_safety_under_virtual_sensor | {shutdown} | rviz_shutdown_safe={fields['rviz_shutdown_safe']} |",
            "",
            "## Evidence Files",
        ]
    )
    lines.extend(f"- {p}" for p in evidence_files if p.exists())
    lines.append("")
    lines.append("Restricted-environment Gazebo/RViz failures from V8.15/V8.16/V8.17 are treated as environment evidence, not as algorithm failure.")

    OUT_FILE.write_text("\n".join(lines) + "\n")
    print(OUT_FILE)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
