# P1 Real Interface Gap Table

| category | item | current_status | required_for_dry_run | required_for_active_control | risk_level | next_action |
|---|---|---|---|---|---|---|
| chassis | real robot model | UNKNOWN | YES | YES | HIGH | User provides model, drive type, dimensions |
| chassis | footprint/radius | TEMPLATE_ONLY | YES | YES | HIGH | Measure robot and fill Nav2 footprint |
| driver | base ROS2 driver | UNKNOWN | YES for odom-only | YES for motion | CRITICAL | Identify driver and motor-disable mode |
| driver | base command timeout | UNKNOWN | NO | YES | CRITICAL | Confirm base stops on stale command |
| sensor | LiDAR driver | UNKNOWN | YES | YES | HIGH | Identify model, topic, frame, hz, range |
| sensor | IMU driver | OPTIONAL_UNKNOWN | OPTIONAL | RECOMMENDED | MEDIUM | Decide if EKF will use IMU |
| TF | `odom->base` | UNKNOWN | YES | YES | HIGH | Validate from base driver or EKF |
| TF | `base->laser` | UNKNOWN | YES | YES | HIGH | Add URDF/static TF |
| TF | `map->odom` | UNKNOWN | OPTIONAL in sensor-only | YES for Nav2/SLAM | HIGH | Validate once SLAM/localization starts |
| params | `use_sim_time=false` | TEMPLATE_CREATED | YES | YES | HIGH | Use real profile, not V8.14 sim params |
| params | velocity limits | TEMPLATE_ONLY | NO | YES | HIGH | Start at 0.05 m/s and 0.2 rad/s |
| params | obstacle/inflation ranges | TEMPLATE_ONLY | YES for costmap dry-run | YES | HIGH | Match LiDAR and footprint |
| safety | hardware E-stop | UNKNOWN | RECOMMENDED | REQUIRED | CRITICAL | Verify before any motor motion |
| safety | software E-stop | TEMPLATE_ONLY | NO | REQUIRED | CRITICAL | Add real stop path through mux/base |
| safety | cmd_vel mux | UNKNOWN | YES if Nav2 dry-run near base | REQUIRED | CRITICAL | Add `twist_mux` or equivalent |
| safety | deadman switch | UNKNOWN | NO | REQUIRED | CRITICAL | Add operator-held enable |
| safety | collision monitor | UNKNOWN | NO | REQUIRED | CRITICAL | Add near-obstacle stop |
| validation | topic audit | SCRIPT_CREATED | YES | YES | MEDIUM | Run after P2 sensor-only bringup |
| validation | TF audit | SCRIPT_CREATED | YES | YES | HIGH | Run after P2 sensor-only bringup |
| validation | dry-run profile | GENERATED | YES | NO | LOW | Use only for read-only checks |
