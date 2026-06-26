# V2 Quick Start

## Run

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
GROUND_EXPLORE_ROS_DOMAIN_ID=118 GROUND_EXPLORE_GAZEBO_MASTER_URI=http://127.0.0.1:11520 bash run_v2_restore_visual_nokill.sh
```

## Stop

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
bash stop_v2_restore_visual_owned.sh
```

## Faster RViz Only

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
ROS_DOMAIN_ID=118 bash scripts/run_v2_fast_rviz_observe.sh
```

## Gazebo GUI Attach

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
GROUND_EXPLORE_GAZEBO_MASTER_URI=http://127.0.0.1:11520 bash scripts/attach_v2_gazebo_gui.sh
```

## Benchmark Worlds

```bash
cd /home/nuaa/ZHY/Ground_Explore_v2
bash scripts/run_v2_benchmark_large_corridor_maze_visual.sh
bash scripts/run_v2_benchmark_large_rooms_visual.sh
bash scripts/run_v2_benchmark_large_warehouse_visual.sh
```
