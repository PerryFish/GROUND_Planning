# Jetson Nano Risk Register

| risk | level | symptom | cause | impact | mitigation | test_before_motion |
| --- | --- | --- | --- | --- | --- | --- |
| Jetson Nano CPU/RAM insufficient | HIGH | High load, dropped topics, delayed control | Nano resource limit | Unsafe latency or failed planning | Start with Option B; monitor `tegrastats`, `htop` | Run read-only load checks with drivers on |
| Stereo camera load too high | HIGH | Frame drops, CPU spikes, thermal throttle | Depth processing on Nano | Planner delays | First stage use LiDAR only; offload stereo | Run camera alone and with LiDAR |
| RViz on Nano is slow | MEDIUM | UI freezes, high memory | GPU/CPU load | Debug unreliable | Run RViz on host | Start remote RViz only |
| `/scan` frame wrong | HIGH | SLAM map rotates/jumps | Bad `frame_id` or TF | Invalid map/costmap | Fix frame and static TF | Echo `/scan`, inspect TF |
| `/odom` drift | HIGH | Robot pose drifts while still | Encoder/IMU calibration | Nav2 instability | Tune base driver and fusion | Stationary odom test |
| TF tree broken | HIGH | Nav2 transform errors | Missing/duplicate TF | Nav2 fails or unsafe plan | Use single TF owner | `view_frames` before motion |
| `base_link`/`base_footprint` confusion | MEDIUM | Costmap offset | Frame mismatch | Bad obstacle placement | Define one convention | TF and costmap check |
| `cmd_vel` direct to motor | CRITICAL | Robot moves on raw Nav2 command | Missing safety chain | Unsafe motion | Require mux/limiter/deadman | Verify topic subscribers |
| No hardware estop | CRITICAL | Cannot stop robot if ROS fails | Missing hardware safety | Injury/damage risk | Install physical estop | Press test with wheels raised |
| No deadman | CRITICAL | Robot continues after operator loss | Missing heartbeat | Unsafe runaway | Add deadman/mux | Stop heartbeat test |
| Nav2 footprint wrong | HIGH | Robot clips obstacles | TurtleBot3 params reused | Collision | Measure robot footprint | Costmap footprint visualization |
| Inflation radius too small | HIGH | Path too close to obstacles | Sim params reused | Collision | Increase conservatively | Dry-run costmap check |
| LiDAR blind zone | MEDIUM | Obstacles missed | Mounting/FOV | Collision | Add bumper/ultrasonic/collision monitor | Physical obstacle test |
| Camera depth noise | MEDIUM | False obstacles | Calibration/lighting | Planner instability | Filter or disable first stage | Static scene depth test |
| DDS discovery failure | HIGH | Host cannot see topics | Network/multicast/RMW | No remote planning/RViz | Match env; fixed IP; test DDS | Topic list across machines |
| ROS_DOMAIN_ID mismatch | HIGH | No topics across machines | Env mismatch | System split | Set same domain | Echo env on both machines |
| RMW mismatch | MEDIUM | Partial discovery | Middleware differences | Debug delay | Use compatible RMW | Cross-machine topic echo |
| ROS_LOCALHOST_ONLY wrong | HIGH | Only local topics visible | Env set to 1 | Host cannot connect | Set 0/unset | Cross-machine topic list |
| Network latency | HIGH | Delayed commands | Wi-Fi congestion | Unsafe control | Prefer wired or strong local router | Ping and topic hz |
| Battery voltage sag | HIGH | Jetson resets, base glitches | Motor load | Loss of control | Separate power, monitor voltage | Load test without autonomy |
| Wheel slip | MEDIUM | Odom wrong | Floor/tires/speed | Bad localization | Low speed, IMU fusion | Manual short move |
| Return home path unsafe | HIGH | Robot tries blocked path | Map changed/poor planning | Collision | Test in known area; keep estop | Dry-run and short return |
| `use_sim_time` not false | HIGH | Time and TF fail | Sim setting reused | Nodes stall | Set false in real params | Check parameters |
| `/cmd_vel_nav` and `/cmd_vel_safe` mixed | CRITICAL | Unsafe command path | Topic remap error | Raw command to base | Explicit topic mapping | Inspect subscribers before motion |

