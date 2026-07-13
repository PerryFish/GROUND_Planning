# Current Code Optimization Suggestions V1

root=/home/nuaa/ZHY/Ground_Explore_v4
scope=STATIC_AUDIT_ONLY
algorithm_modified=NO

## MUST_FIX_BEFORE_REAL_ROBOT

| item | current_observation | required_fix |
|---|---|---|
| Separate sim and real entrypoints | V8.14 main entrypoint starts Gazebo and TurtleBot3 spawn | Add explicit `sim`, `real_dry_run`, and `real_active` launch/script profiles |
| Prevent uncontrolled real `/cmd_vel` | Current Nav2/manual/explore/return-home flow can produce `/cmd_vel`; emergency stop also publishes zero on fixed domains | For dry run, remap Nav2 output away from base. For active mode, route through mux, limiter, deadman, collision monitor, and base timeout |
| Replace simulation time | Configs and launch files use `use_sim_time: true` | Real profiles must set `use_sim_time=false` |
| Replace TurtleBot3 geometry | URDF/SDF/world and Nav2 radius are TurtleBot3 waffle/TB3-style | Add measured real URDF/xacro, footprint, sensor frames, velocity, acceleration, and stopping-distance parameters |
| Replace Gazebo odom/scan assumptions | `/odom` and `/scan` are assumed to exist from simulation | Add real base and LiDAR drivers with topic remaps and validation |
| Add real safety chain | Current emergency stop is process cleanup plus zero cmd publish | Add hardware E-stop, teleop override, mode switch, command timeout, near-obstacle stop, and low-battery/comm-loss handling |
| Validate TF tree | Current selection checks `map/base_link` or `map/base_footprint` after sim startup | Real profile must verify `map->odom`, `odom->base`, `base->laser`, and static TF before Nav2 |
| Replace return-home source | Current home pose can fall back to simulation spawn pose `0.6,0.6` | Real return home must record actual starting pose after SLAM/localization is valid |
| Review ROS_DOMAIN_ID and localhost | V8.14 selects clean local domains and sets `ROS_LOCALHOST_ONLY=1` | Real robot may need cross-machine DDS discovery; define domain and network profile deliberately |
| Replace graph quarantine behavior for real | Quarantine was designed to avoid stale sim/Nav2 graph pollution | Real robot graph may include persistent drivers; quarantine must whitelist real driver nodes |

## SHOULD_OPTIMIZE

| item | current_observation | recommendation |
|---|---|---|
| Version-script layering | V8.14 depends on helpers named V8.6, V8.9, V8.10, V8.13 | Freeze V8.14 as a sim release and create stable, version-neutral real entrypoints |
| Missing V8.14.1 files | Requested `v8_14_1` scripts and summary were NOT_FOUND | Either add documented V8.14.1 artifacts or update docs to point only to V8.14 |
| Topic/frame hardcoding | Many modules assume `/scan`, `/odom`, `/map`, `/cmd_vel`, `base_link`, `base_footprint` | Use profile variables or YAML substitutions for real robot topic mapping |
| RViz keepalive | Keepalive restarts RViz when closed | Disable by default for real field tests, where operator closing RViz should not affect autonomy |
| Logging growth | Many run reports and packages accumulate under `test-log` and `reports` | Add retention policy and bag/report naming convention |
| Nav2 active checks | Observe-only lifecycle checker is good for sim | Add real dry-run checker that confirms cmd output is isolated from the physical base |
| Watchdog thresholds | Current odom/cmd/path thresholds were tuned for sim | Add real low-speed thresholds and slip-aware progress detection |
| Explore fallback | Fallback frontier driver can send additional goals | Gate fallback behind active-mode safety and bounded operating area |

## OPTIONAL

| item | recommendation |
|---|---|
| Docker or devcontainer | Useful for repeatable lab machines, but not required before first real dry run |
| systemd service | Add after manual launch order is stable |
| richer experiment metrics | Add coverage area, path length, time-to-frontier, replans, recovery count, and map entropy after real basics work |
| web dashboard | Optional operator convenience; RViz and reports are enough initially |
| AMCL profile | Add if experiments switch from unknown-environment SLAM to known-map navigation |

## DO_NOT_TOUCH_NOW

| item | reason |
|---|---|
| Stable V8.14 sim entrypoint | It is the current working baseline; avoid destabilizing it while creating real profiles |
| Core explore_lite algorithm | Current user is satisfied with sim exploration quality |
| Existing Gazebo launch files | Keep them as the reproducible sim baseline |
| Existing reports and test logs | They preserve debugging history and release evidence |
| `/opt/ros/humble` packages | Do not modify upstream ROS installation; adapt in local workspace/profile files |
