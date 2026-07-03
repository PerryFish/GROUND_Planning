# W7 Visual Clean Commands

Generated: 2026-06-30

Terminal 1: Gazebo GUI + Nav2 + SLAM

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_nav2_slam_visual_clean.sh
```

Terminal 2: RViz

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_rviz_visual_clean.sh
```

Terminal 3: manual goal test

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_manual_goal_visual_test.sh
```

Terminal 4: explore_lite

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_m_explore_visual_clean.sh
```

Logs:

```bash
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/tb3_nav2_slam_visual_clean.log
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/rviz_visual_clean.log
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/m_explore_visual_clean.log
```
