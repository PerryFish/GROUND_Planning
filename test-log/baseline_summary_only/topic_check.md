# Ground Explore Topic Check

Generated: 2026-06-24T15:45:55+08:00


## ros2 node list
```bash
ros2 node list 
```

```text
/behavior_server
/bt_navigator
/bt_navigator_navigate_through_poses_rclcpp_node
/bt_navigator_navigate_to_pose_rclcpp_node
/controller_server
/explore_node
/gazebo
/global_costmap/global_costmap
/launch_ros_30
/lifecycle_manager_navigation
/lifecycle_manager_slam
/local_costmap/local_costmap
/map_saver
/nav2_container
/planner_server
/robot_state_publisher
/slam_toolbox
/smoother_server
/transform_listener_impl_55d4bd39a360
/transform_listener_impl_60a118dfa128
/transform_listener_impl_7835bc001e70
/transform_listener_impl_7835c4001e70
/transform_listener_impl_7835d8001e70
/transform_listener_impl_7835dc001e90
/turtlebot3_diff_drive
/turtlebot3_imu
/turtlebot3_joint_state
/turtlebot3_laserscan
/velocity_smoother
/waypoint_follower

```

## ros2 topic list
```bash
ros2 topic list 
```

```text
/behavior_server/transition_event
/behavior_tree_log
/bond
/bt_navigator/transition_event
/clock
/cmd_vel
/cmd_vel_nav
/cmd_vel_teleop
/controller_server/transition_event
/cost_cloud
/diagnostics
/evaluation
/explore/frontiers
/explore/resume
/explore/status
/global_costmap/costmap
/global_costmap/costmap_raw
/global_costmap/costmap_updates
/global_costmap/footprint
/global_costmap/global_costmap/transition_event
/global_costmap/published_footprint
/goal_pose
/imu
/joint_states
/local_costmap/clearing_endpoints
/local_costmap/costmap
/local_costmap/costmap_raw
/local_costmap/costmap_updates
/local_costmap/footprint
/local_costmap/local_costmap/transition_event
/local_costmap/published_footprint
/local_costmap/voxel_grid
/local_plan
/map
/map_metadata
/map_saver/transition_event
/map_updates
/marker
/odom
/parameter_events
/performance_metrics
/plan
/plan_smoothed
/planner_server/transition_event
/pose
/preempt_teleop
/received_global_plan
/robot_description
/rosout
/scan
/slam_toolbox/feedback
/slam_toolbox/graph_visualization
/slam_toolbox/scan_visualization
/slam_toolbox/update
/smoother_server/transition_event
/speed_limit
/tf
/tf_static
/transformed_global_plan
/velocity_smoother/transition_event
/waypoint_follower/transition_event

```

## ros2 action list
```bash
ros2 action list 
```

```text
/assisted_teleop
/backup
/compute_path_through_poses
/compute_path_to_pose
/drive_on_heading
/follow_path
/follow_waypoints
/navigate_through_poses
/navigate_to_pose
/smooth_path
/spin
/wait

```

## Required Topic Presence

- `/map`: PASS
- `/scan`: PASS
- `/odom`: PASS
- `/tf`: PASS
- `/tf_static`: PASS
- `/cmd_vel`: PASS
- `/explore/frontiers`: PASS

## Frontier/Explore Topic Discovery

/explore/frontiers
/explore/resume
/explore/status
/marker


## Required Action Presence

- `/navigate_to_pose`: PASS

## sample /map
```bash
timeout 8s ros2 topic echo --once /map 
```

```text
header:
  stamp:
    sec: 709
    nanosec: 540000000
  frame_id: map
info:
  map_load_time:
    sec: 0
    nanosec: 0
  resolution: 0.05000000074505806
  width: 112
  height: 103
  origin:
    position:
      x: -2.953900120394433
      y: -2.5784082255535257
      z: 0.0
    orientation:
      x: 0.0
      y: 0.0
      z: 0.0
      w: 1.0
data:
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- 100
- -1
- 100
- -1
- -1
- -1
- 100
- -1
- 100
- -1
- -1
- -1
- -1
- -1
- 100
- -1
- 100
- -1
- 100
- 100
- 100
- -1
- 100
- 100
- 100
- 100
- -1
- 100
- 100
- 100
- 100
- 100
- 100
- 100
- 100
- 100
- 100
- 100
- 100
- 100
- 100
- 100
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- -1
- '...'
---

```

## sample /odom
```bash
timeout 8s ros2 topic echo --once /odom 
```

```text
header:
  stamp:
    sec: 712
    nanosec: 771000000
  frame_id: odom
child_frame_id: base_footprint
pose:
  pose:
    position:
      x: -2.2225419049381365
      y: -0.2743964913059345
      z: 0.00872504137617897
    orientation:
      x: 0.00022971539012871147
      y: 0.0007424333867026383
      z: -0.28516550343183955
      w: 0.9584779766254263
  covariance:
  - 1.0e-05
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 1.0e-05
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 1000000000000.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 1000000000000.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 1000000000000.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.001
twist:
  twist:
    linear:
      x: 3.747223704173268e-05
      y: 1.4244951965269235e-06
      z: 0.0
    angular:
      x: 0.0
      y: 0.0
      z: -0.0002717104727961312
  covariance:
  - 1.0e-05
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 1.0e-05
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 1000000000000.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 1000000000000.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 1000000000000.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.0
  - 0.001
---

```

## sample /scan
```bash
timeout 8s ros2 topic echo --once /scan 
```

```text
header:
  stamp:
    sec: 713
    nanosec: 940000000
  frame_id: base_scan
angle_min: 0.0
angle_max: 6.28000020980835
angle_increment: 0.01749303564429283
time_increment: 0.0
scan_time: 0.0
range_min: 0.11999999731779099
range_max: 20.0
ranges:
- 1.3239988088607788
- 1.3333489894866943
- 1.3725926876068115
- 4.067157745361328
- 4.065536022186279
- 4.078828811645508
- 4.07594633102417
- 4.063281536102295
- 4.14801549911499
- 2.379927635192871
- 2.3142378330230713
- 2.2898683547973633
- 2.294003486633301
- 2.290480852127075
- 2.3115131855010986
- 2.3087074756622314
- 4.499454498291016
- 3.36887264251709
- 3.3491644859313965
- 3.326315402984619
- 3.360788106918335
- 3.4109506607055664
- 4.642404079437256
- 4.6514201164245605
- 4.706068992614746
- 4.73154878616333
- 4.786570072174072
- 4.796890735626221
- 4.839993953704834
- 4.896261692047119
- 4.931035995483398
- 4.849066734313965
- 4.779214859008789
- 4.739127159118652
- 4.684150218963623
- 3.306041955947876
- 2.2019598484039307
- 2.1631250381469727
- 1.1164991855621338
- 1.0951591730117798
- 1.0889447927474976
- 1.051918387413025
- 1.0625693798065186
- 1.0575273036956787
- 1.0671510696411133
- 1.0433788299560547
- 1.0580220222473145
- 1.0566211938858032
- 1.0702022314071655
- 1.0941271781921387
- 1.0981031656265259
- 1.136328935623169
- 4.736017227172852
- 3.5256078243255615
- 3.4947140216827393
- 3.485840082168579
- 3.519718885421753
- 3.6005969047546387
- 4.6506757736206055
- 4.632971286773682
- 4.641931533813477
- 2.5351130962371826
- 2.5023105144500732
- 2.491070032119751
- 2.4731926918029785
- 2.516679525375366
- 2.545269250869751
- 4.309554100036621
- 4.330785274505615
- 4.315823554992676
- 4.326308727264404
- 4.347609996795654
- 4.347821235656738
- 4.312696933746338
- 4.243856430053711
- 4.1605682373046875
- 4.0663557052612305
- 1.7089861631393433
- 1.6881623268127441
- 1.649500846862793
- 1.6481479406356812
- 1.629537582397461
- 1.6337707042694092
- 1.6360892057418823
- 1.6524659395217896
- 1.6638036966323853
- 1.7223286628723145
- 3.445282459259033
- 3.381889820098877
- 3.3420608043670654
- 3.3131728172302246
- 3.2579236030578613
- 3.228726625442505
- 3.2052853107452393
- 3.167255163192749
- 3.1471073627471924
- 3.1084907054901123
- 3.0999014377593994
- 3.059110403060913
- 3.0376200675964355
- 2.893174886703491
- 2.5406529903411865
- 2.403225898742676
- 2.3968162536621094
- 2.3728630542755127
- 2.3576745986938477
- 2.3320183753967285
- 2.3003532886505127
- 2.3203258514404297
- 2.3115434646606445
- 2.3173844814300537
- 2.2074592113494873
- 2.085575580596924
- 2.0231435298919678
- 1.9021074771881104
- 1.8176683187484741
- 1.7669140100479126
- 1.6848326921463013
- 1.6192331314086914
- 1.5455280542373657
- 1.5183082818984985
- 1.4582451581954956
- 1.4209532737731934
- 1.3820745944976807
- 1.3194427490234375
- 1.2883224487304688
- 1.2582627534866333
- 1.231300711631775
- '...'
intensities:
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- 0.0
- '...'
---

```

## sample /explore/frontiers
```bash
timeout 8s ros2 topic echo --once /explore/frontiers 
```

```text

```

## sample /explore/status
```bash
timeout 8s ros2 topic echo --once /explore/status 
```

```text
status: exploration_started
---

```
