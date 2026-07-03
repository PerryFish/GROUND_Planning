# G7 RViz Visual Check

Generated: 2026-06-29T15:37:16+08:00

## Recommended RViz Configuration

- Fixed Frame: `map`
- Map: `/map`
- TF: enabled
- RobotModel: enabled
- LaserScan: `/scan`
- Path: Nav2 global/local plan topics when present
- MarkerArray or Marker: `/explore/frontiers` or equivalent frontier marker topic
- Costmaps: Nav2 global/local costmap topics when present

## Command Executed

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
timeout 20s bash scripts/run_rviz.sh || true
```

## Result

```text
rviz_visual=DISPLAY_LIMITATION
DISPLAY=:0
DISPLAY_ENVIRONMENT_LIMITATION=YES
```

## RViz Log Evidence

```text
qt.qpa.xcb: could not connect to display :0
Could not load the Qt platform plugin "xcb"
DISPLAY_ENVIRONMENT_LIMITATION=YES
```

## Visualization Status

- RViz process launch attempted: `YES`
- Fixed Frame `map` verified visually: `NO`, display unavailable
- `/map` visualized: `NO`, no running ROS graph and display unavailable
- RobotModel visualized: `NO`
- `/scan` visualized: `NO`
- `/explore/frontiers` visualized: `NO`
- Nav2 path/costmap topic visualized: `NO`

## Headless Evidence

Headless topic/action checks are preserved in:

- `/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/topic_check.md`
- `/home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/smoke_test_180s_summary.md`

## Manual Three-Terminal Reproduction

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_tb3_nav2_slam.sh
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_m_explore.sh
cd /home/nuaa/ZHY/Ground_Explore_v4 && bash scripts/run_rviz.sh
```
