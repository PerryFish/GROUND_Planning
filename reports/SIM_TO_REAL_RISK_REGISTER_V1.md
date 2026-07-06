# Sim To Real Risk Register V1

| risk | impact | probability | mitigation | test_before_real_robot |
|---|---|---:|---|---|
| topic mismatch | Nav2/SLAM/explore do not receive data or send commands to wrong topic | HIGH | Create topic mapping table and remaps for `/scan`, `/odom`, `/cmd_vel`, `/map` | Run dry-run auditor and `ros2 topic info` checks |
| TF mismatch | Costmaps fail, robot appears out of bounds, goals unsafe | HIGH | Validate `map->odom->base` and `base->laser` with measured URDF/static TF | `tf2_echo`, `view_frames`, Nav2 dry-run |
| odom drift | SLAM and planning degrade; return home unreliable | HIGH | Use encoder calibration and EKF with IMU if available | Straight-line and rotation odom validation |
| LiDAR noise | False obstacles or missed obstacles | MEDIUM | Tune filtering, obstacle ranges, inflation, transform tolerance | Sensor-only bag replay and costmap visualization |
| footprint mismatch | Robot clips obstacles or refuses valid corridors | HIGH | Measure chassis footprint and set polygon/radius plus safety margin | Static obstacle clearance test |
| speed too high | Collision or loss of control | HIGH | Conservative velocity/acceleration limits and hardware speed cap | Wheels-up test, then low-speed empty-area manual goal |
| obstacle inflation too small | Planner routes too close to obstacles | HIGH | Inflation radius based on footprint, localization error, stopping distance | Costmap inspection with known obstacles |
| return home collision risk | Robot drives through newly discovered obstacles or unsafe route | MEDIUM | Require valid costmaps, low speed, cancel conditions, operator supervision | Short return-home test in bounded area |
| emergency stop not real | Software stop fails to stop physical robot | HIGH | Hardware E-stop, base command timeout, mux E-stop channel | E-stop validation before any autonomous motion |
| RViz/remote desktop delay | Operator sees stale state and reacts late | MEDIUM | Treat RViz as visualization only; use local E-stop and conservative speed | Network latency check and local observer |
| CPU overload | Dropped scans, stale TF, delayed control | MEDIUM | Profile CPU, reduce RViz load, record diagnostics | Sensor-only and Nav2 dry-run CPU monitoring |
| network delay | DDS discovery or command latency issues | MEDIUM | Define wired/Wi-Fi profile, ROS_DOMAIN_ID, localhost/multicast policy | Multi-machine graph and ping/latency test |
| SLAM failure in reflective/dynamic environment | Map corruption, bad localization, unsafe goals | MEDIUM | Start in simple environment, tune SLAM, add abort on map/TF instability | Small-loop SLAM validation and bag review |
| exploration goal unsafe | Frontier is behind obstacle, near stairs, outside allowed area | HIGH | Add bounded exploration area, keepout zones, collision monitor, operator approval for first tests | Low-speed small-area exploration |
| cmd_vel uncontrolled output | Nav2/explore/return-home moves robot unexpectedly | HIGH | Dry-run remap, twist mux, deadman, mode switch, command timeout | Verify no physical base subscriber before dry run; verify mux before active |
