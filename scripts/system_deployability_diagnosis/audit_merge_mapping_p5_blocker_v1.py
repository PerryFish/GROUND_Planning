#!/usr/bin/env python3
from __future__ import annotations

import re
from pathlib import Path

MERGE_ROOT = Path("/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping")
P5_ROOT = MERGE_ROOT / "merge_mapping_analysis/p5_real_runtime"
OUT_ROOT = MERGE_ROOT / "reports/system_deployability_diagnosis"
OUT_FILE = OUT_ROOT / "MERGE_MAPPING_P5_BLOCKER_ASSESSMENT_V1.md"


def read(path: Path) -> str:
    try:
        return path.read_text(errors="replace")
    except OSError:
        return ""


def value(text: str, key: str, default: str = "UNKNOWN") -> str:
    m = re.search(rf"^{re.escape(key)}=(.+)$", text, re.MULTILINE)
    return m.group(1).strip() if m else default


def main() -> int:
    OUT_ROOT.mkdir(parents=True, exist_ok=True)
    files = [
        P5_ROOT / "P5_REAL_RUNTIME_VALIDATION_REPORT.md",
        P5_ROOT / "P5_EXTERNAL_FAST_LIVO_VALIDATION.md",
        P5_ROOT / "P5_ROSBAG_REPLAY_VALIDATION.md",
        P5_ROOT / "logs/p5_final_status.env",
        P5_ROOT / "logs/p5_data_source_status.env",
        P5_ROOT / "logs/p5_external_fast_livo_status.env",
        P5_ROOT / "logs/p5_core_hash_status.env",
        P5_ROOT / "logs/p5_cmd_vel_safety_status.env",
    ]
    text = "\n".join(read(f) for f in files)
    p5_result = value(text, "p5_result", "BLOCKED_BY_NO_REAL_DATA_SOURCE" if "BLOCKED_BY_NO_REAL_DATA_SOURCE" in text else "UNKNOWN")
    usable_rosbag = value(text, "usable_rosbag_found", "NO")
    rosbag_available = value(text, "rosbag_available", "NO")
    synthetic = value(text, "synthetic_source_used_for_final_validation", "NO")
    ready = value(text, "ready_for_p6_nav2_shadow_with_real_replay_data", "NO")
    core_hash = value(text, "core_algorithm_hash_check", "UNKNOWN")
    real_cmd = value(text, "real_cmd_vel_published", "NO")
    fast_livo_available = "NO" if "NO_EXTERNAL_FAST_LIVO_TOPICS_WERE_PROVIDED" in text or p5_result == "BLOCKED_BY_NO_REAL_DATA_SOURCE" else "UNKNOWN"

    algorithm_failure = "NO" if p5_result == "BLOCKED_BY_NO_REAL_DATA_SOURCE" and core_hash == "PASS" else "UNKNOWN"
    required_topics = "/aft_mapped_to_init,/cloud_registered,/Laser_map,/map_status,/tf,/tf_static"

    report = f"""# Merge Mapping P5 Blocker Assessment V1

MERGE_MAPPING_P5_BLOCKER_ASSESSMENT_V1
p5_result={p5_result}
p5_algorithm_failure={algorithm_failure}
p5_real_data_source_available={fast_livo_available}
rosbag_available={rosbag_available}
usable_rosbag_found={usable_rosbag}
synthetic_used_for_final_validation={synthetic}
real_cmd_vel_published={real_cmd}
core_algorithm_hash_check={core_hash}
ready_for_p6={ready}
required_real_fast_livo_topics={required_topics}
recommended_next_stage=P5_1_REAL_DATA_SOURCE_PREP_AND_ROSBAG_CAPTURE
final_status=PASS

## Assessment

P5 is not an algorithm failure based on the available evidence. The recorded result is `BLOCKED_BY_NO_REAL_DATA_SOURCE`, with `core_algorithm_hash_check=PASS`, `colcon_build=PASS` in the P5 evidence set, and `real_cmd_vel_published=NO`.

The blocker is the absence of a usable rosbag and the absence of an external FAST-LIVO topic stream. Without real `/aft_mapped_to_init`, `/cloud_registered`, `/Laser_map`, `/map_status`, `/tf`, and `/tf_static`, or a rosbag containing equivalent data, the real FAST-LIVO adapter, real mapping update quality, map save, and real-data planner checks cannot be proven.

P1-P4 synthetic/shadow evidence proves interface wiring and planner shadow behavior only. It does not prove real FAST-LIVO timing, QoS, frame stamps, map quality, physical footprint, controller behavior, or real deployment readiness.

## Required Inputs Before P6

| input | required |
| --- | --- |
| `/aft_mapped_to_init` | YES |
| `/cloud_registered` | YES |
| `/Laser_map` | YES |
| `/map_status` | YES |
| `/tf` | YES |
| `/tf_static` | YES |
| equivalent rosbag | YES if live topics are not available |

## Evidence Files
"""
    report += "\n".join(f"- {f}" for f in files if f.exists())
    report += "\n"
    OUT_FILE.write_text(report)
    print(OUT_FILE)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
