# H8 Host Visual v2 Commands

Generated: 2026-06-30

Preferred Terminal 1:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_nav2_slam_host_visual_v2.sh
```

Fallback Terminal 1 if preferred launch segfaults or `gzserver` exits 255:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_tb3_split_visual_bringup_v2.sh
```

Terminal 2:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_rviz_host_visual_v2.sh
```

Terminal 3:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_manual_goal_host_visual_v2.sh
```

Terminal 4:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v4
bash scripts/run_m_explore_host_visual_v2.sh
```

Logs:

```bash
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/tb3_host_visual_v2.log
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/rviz_host_visual_v2.log
tail -f /home/nuaa/ZHY/Ground_Explore_v4/test-log/latest/m_explore_host_visual_v2.log
```
