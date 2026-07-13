#!/usr/bin/env python3
from pathlib import Path

ROOT = Path("/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping")
log_dir = ROOT / "merge_mapping_analysis/p5_real_runtime/logs"
log_dir.mkdir(parents=True, exist_ok=True)
status = log_dir / "p5_map_update_quality_status.env"
status.write_text(
    "derived_map_quality=FAIL\n"
    "derived_map_not_empty=NO\n"
    "derived_map_not_all_unknown=NO\n"
    "derived_map_not_all_free=NO\n"
    "pointcloud_not_empty=NO\n"
    "reason=NO_REAL_OR_REPLAY_DATA_SOURCE_RUNNING\n",
    encoding="utf-8",
)
print(status.read_text(encoding="utf-8"), end="")

