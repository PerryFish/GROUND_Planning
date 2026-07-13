#!/usr/bin/env python3
from pathlib import Path

ROOT = Path("/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping")
log_dir = ROOT / "merge_mapping_analysis/p5_real_runtime/logs"
log_dir.mkdir(parents=True, exist_ok=True)
status = log_dir / "p5_frame_stamp_status.env"
status.write_text(
    "frame_stamp_check=FAIL\n"
    "reason=NO_REAL_OR_REPLAY_DATA_SOURCE_RUNNING\n"
    "tf_nav2_compat_closure=FAIL\n"
    "tf_bimodal_ground_closure=FAIL\n",
    encoding="utf-8",
)
print(status.read_text(encoding="utf-8"), end="")

