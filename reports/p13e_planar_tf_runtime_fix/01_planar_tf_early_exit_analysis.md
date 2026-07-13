# Planar TF early-exit analysis

- Latest real online smoke: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p13c_clean_full_pipeline/v6_p13c_smoke_20260712_145517`
- Start/end: 2026-07-12 14:55:17 / 14:59:32 +0800
- Main rc: 2; exit stage: `READINESS_GATE`; last completed: `STARTING_BAG_PLAY`
- Bridge PID: 154605; exit code: not captured by the old process manager
- Classification: `PLANAR_TF_DUPLICATE_USE_SIM_TIME_STILL_PRESENT` in that pre-fix run

Complete bridge error stack:

```text
Traceback (most recent call last):
  File "/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/host_runtime/p13c/tools/p13c_planar_tf_bridge.py", line 89, in <module>
    main()
  File "/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/host_runtime/p13c/tools/p13c_planar_tf_bridge.py", line 80, in main
    node = PlanarTFBridge()
  File "/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/host_runtime/p13c/tools/p13c_planar_tf_bridge.py", line 26, in __init__
    self.declare_parameter("use_sim_time", True)
  File "/opt/ros/humble/local/lib/python3.10/dist-packages/rclpy/node.py", line 367, in declare_parameter
    return self.declare_parameters('', [args], ignore_override)[0]
  File "/opt/ros/humble/local/lib/python3.10/dist-packages/rclpy/node.py", line 489, in declare_parameters
    raise ParameterAlreadyDeclaredException(parameters_already_declared)
rclpy.exceptions.ParameterAlreadyDeclaredException: ('Parameter(s) already declared', ['use_sim_time'])
```

