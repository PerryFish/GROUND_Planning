# Jetson Nano Real Robot Safety Requirements

The V8.18 simulation emergency stop is a simulation cleanup and process shutdown helper. It is not a real hardware emergency stop and must not be treated as sufficient for active control of the vehicle.

## Required Before Any Real Ground Motion

| requirement | minimum expectation |
| --- | --- |
| Hardware emergency stop | Physical button or switch that disables motor power/control independent of ROS. |
| Software emergency stop | ROS-side command path that forces safe zero velocity and blocks autonomy. |
| cmd_vel mux | Explicit control arbitration between manual, autonomous, and emergency modes. |
| Deadman switch | Robot stops when operator heartbeat/input is lost. |
| Speed limiter | Initial max linear x <= 0.05 m/s; initial max angular z <= 0.2 rad/s. |
| Collision monitor | Stops or limits commands near obstacles. |
| Near-distance stop | LiDAR/bumper/ultrasonic stop before collision range. |
| Personnel safety | People stay out of test area during active motion. |
| Raised-wheel first motion | First motor command test must be with wheels off the ground. |
| Logging | Record system, topics, TF, odom, and command-chain state. |
| Failure stop | Network loss, node crash, driver timeout, and DDS loss must stop motors. |
| Battery protection | Low-voltage state must warn and stop experiments. |
| Control modes | Manual mode, autonomous mode, and emergency mode must be explicit. |

## Required Safe Command Chain

Recommended chain:

```text
Nav2 /cmd_vel_nav
-> velocity_smoother / limiter
-> collision_monitor
-> deadman / mux
-> /cmd_vel_safe
-> base_driver
-> motor_controller
```

Raw Nav2 output must never be directly connected to motor control. The final base command topic may be named `/cmd_vel`, but only if it is produced by the safety chain.

## Initial Motion Limits

```yaml
active_control_enabled: false
initial_max_linear_x: 0.05
initial_max_angular_z: 0.2
require_hardware_estop: true
require_deadman: true
require_cmd_vel_mux: true
require_collision_monitor: true
require_low_speed_first: true
```

## Safety Gate

Do not proceed to active ground motion until all are true:

- Hardware estop tested.
- Software estop tested.
- Base driver command timeout tested.
- `/cmd_vel_nav` cannot directly drive motors.
- `/cmd_vel_safe` applies speed limits.
- Deadman timeout stops motors.
- Collision monitor or equivalent near-obstacle stop is tested.
- Human operator can stop the robot faster than the robot can reach a hazard.

