#!/usr/bin/env python3
from pathlib import Path


ROOT = Path("/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping")
OUT_DIR = ROOT / "merge_mapping_analysis" / "real_data_requirements_audit"
SCRIPT_DIR = ROOT / "scripts" / "real_data_requirements_audit"

FAST_TOPICS = [
    "/aft_mapped_to_init",
    "/cloud_registered",
    "/Laser_map",
    "/map_status",
    "/path",
    "/planning/esdf_map",
    "/tf",
    "/tf_static",
    "/odom",
    "/scan",
]

RAW_TOPICS = [
    "/livox/lidar",
    "/livox/imu",
    "/camera/color/image_raw",
    "/camera/color/camera_info",
    "/camera/depth/image_rect_raw",
    "/camera/depth/camera_info",
    "/odom",
    "/tf",
    "/tf_static",
]


def command_block(topics, output_expr):
    lines = ["ros2 bag record \\"]
    for topic in topics:
        lines.append(f"  {topic} \\")
    lines.append(f"  -o {output_expr}")
    return "\n".join(lines)


def write_record_script(path: Path, topics, prefix: str) -> None:
    topic_array = " ".join(f'"{topic}"' for topic in topics)
    script = f"""#!/usr/bin/env bash
set -u

ROOT="/home/nuaa/ZHY/Ground_Explore_v4_merge_Mapping"
cd "$ROOT" || exit 1
mkdir -p real_bags

TOPICS=({topic_array})
echo "Checking requested topics before recording..."
if command -v ros2 >/dev/null 2>&1; then
  topic_list="$(timeout 8s ros2 topic list 2>/dev/null || true)"
else
  topic_list=""
  echo "WARN: ros2 command not found; cannot pre-check topic existence."
fi

missing=()
for topic in "${{TOPICS[@]}}"; do
  if ! grep -Fxq "$topic" <<< "$topic_list"; then
    missing+=("$topic")
  fi
done

if [ "${{#missing[@]}}" -gt 0 ]; then
  echo "WARN: These topics are not visible right now:"
  printf '  %s\\n' "${{missing[@]}}"
  echo "Recording can still start; rosbag2 may subscribe when topics appear."
fi

OUT="real_bags/{prefix}_$(date +%Y%m%d_%H%M%S)"
RECORD_TIMEOUT_SEC="${{RECORD_TIMEOUT_SEC:-180}}"
echo "Output: $OUT"
echo "RECORD_TIMEOUT_SEC=$RECORD_TIMEOUT_SEC. Set a different value before running if needed."
timeout "$RECORD_TIMEOUT_SEC"s ros2 bag record \\
"""
    for topic in topics:
        script += f"  {topic} \\\n"
    script += '  -o "$OUT"\n'
    path.write_text(script, encoding="utf-8")
    path.chmod(0o755)


def main() -> None:
    OUT_DIR.mkdir(parents=True, exist_ok=True)
    SCRIPT_DIR.mkdir(parents=True, exist_ok=True)

    fast_cmd = command_block(FAST_TOPICS, "real_bags/fast_livo_output_$(date +%Y%m%d_%H%M%S)")
    raw_cmd = command_block(RAW_TOPICS, "real_bags/raw_sensor_$(date +%Y%m%d_%H%M%S)")
    md = f"""# Rosbag Record Commands

ROSBAG_RECORD_COMMANDS
root={ROOT}
fast_livo_output_record_script={SCRIPT_DIR / 'record_fast_livo_output_bag.sh'}
raw_sensor_record_script={SCRIPT_DIR / 'record_raw_sensor_bag.sh'}

## FAST-LIVO Output Bag

```bash
{fast_cmd}
```

## Raw Sensor Bag

```bash
{raw_cmd}
```

## Safety Notes

- Do not start autonomous exploration while recording.
- Do not let Nav2 publish to the physical base.
- Prefer hand-pushed robot motion or low-speed manual teleoperation.
- Real robot recording must have a hardware emergency stop available.
- The generated shell scripts warn if topics are missing instead of failing immediately.
"""
    (OUT_DIR / "ROSBAG_RECORD_COMMANDS.md").write_text(md, encoding="utf-8")
    write_record_script(SCRIPT_DIR / "record_fast_livo_output_bag.sh", FAST_TOPICS, "fast_livo_output")
    write_record_script(SCRIPT_DIR / "record_raw_sensor_bag.sh", RAW_TOPICS, "raw_sensor")
    print(OUT_DIR / "ROSBAG_RECORD_COMMANDS.md")
    print(SCRIPT_DIR / "record_fast_livo_output_bag.sh")
    print(SCRIPT_DIR / "record_raw_sensor_bag.sh")


if __name__ == "__main__":
    main()
