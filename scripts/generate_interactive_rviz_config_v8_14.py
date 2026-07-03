#!/usr/bin/env python3
import argparse
import os


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--run-dir", required=True)
    parser.add_argument("--output", required=True)
    args = parser.parse_args()
    os.makedirs(args.run_dir, exist_ok=True)
    cfg = """Panels:
  - Class: rviz_common/Displays
    Name: Displays
  - Class: rviz_common/Views
    Name: Views
Visualization Manager:
  Displays:
    - Class: rviz_default_plugins/Grid
      Enabled: true
      Name: Grid
      Plane: XY
    - Class: rviz_default_plugins/TF
      Enabled: true
      Name: TF
      Show Axes: true
      Show Names: false
    - Class: rviz_default_plugins/Map
      Enabled: true
      Name: Map
      Topic:
        Value: /map
      Alpha: 0.75
    - Class: rviz_default_plugins/LaserScan
      Enabled: true
      Name: LaserScan
      Topic:
        Value: /scan
      Size (Pixels): 3
    - Class: rviz_default_plugins/Odometry
      Enabled: true
      Name: Odometry
      Topic:
        Value: /odom
    - Class: rviz_default_plugins/Path
      Enabled: true
      Name: Plan
      Topic:
        Value: /plan
      Color: 25; 120; 255
    - Class: rviz_default_plugins/Path
      Enabled: true
      Name: Received Global Plan
      Topic:
        Value: /received_global_plan
      Color: 255; 190; 40
    - Class: rviz_default_plugins/Path
      Enabled: true
      Name: Global Plan
      Topic:
        Value: /global_plan
      Color: 60; 220; 130
  Global Options:
    Fixed Frame: map
    Frame Rate: 30
  Tools:
    - Class: rviz_default_plugins/Interact
    - Class: rviz_default_plugins/MoveCamera
    - Class: rviz_default_plugins/Select
    - Class: rviz_default_plugins/FocusCamera
    - Class: rviz_default_plugins/Measure
  Views:
    Current:
      Class: rviz_default_plugins/Orbit
      Distance: 8
      Focal Point:
        X: 0
        Y: 0
        Z: 0
      Focal Shape Fixed Size: true
      Focal Shape Size: 0.05
      Invert Z Axis: false
      Name: Interactive Orbit
      Near Clip Distance: 0.01
      Pitch: 0.785
      Target Frame: base_link
      Yaw: 0.785
    Saved:
      - Class: rviz_default_plugins/Orbit
        Distance: 8
        Name: Interactive Orbit
        Pitch: 0.785
        Target Frame: base_link
        Yaw: 0.785
      - Class: rviz_default_plugins/TopDownOrtho
        Name: Top Down
        Target Frame: map
        Scale: 10
"""
    with open(args.output, "w", encoding="utf-8") as f:
        f.write(cfg)
    usage = os.path.join(args.run_dir, "rviz_interactive_usage_v8_14.md")
    with open(usage, "w", encoding="utf-8") as f:
        f.write("# RViz Interactive Usage V8.14\n\n")
        f.write("- Mouse wheel: zoom.\n")
        f.write("- Left drag: rotate the Orbit view.\n")
        f.write("- Middle drag: pan.\n")
        f.write("- To inspect a 2D overhead view, switch Views to Top Down.\n")
        f.write("- If Map shows a warning at startup, wait for SLAM to publish /map.\n")
        f.write("- RobotModel and costmap displays are intentionally disabled for stability.\n")
    print(f"rviz_interactive_config={args.output}")
    print(f"rviz_interactive_usage={usage}")


if __name__ == "__main__":
    main()
