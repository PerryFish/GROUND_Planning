# use_sim_time runtime fix

The directly executed bridge no longer explicitly declares the ROS 2 built-in `use_sim_time` parameter. Its launch command still supplies `-p use_sim_time:=true`.

The no-DDS mock initialization test constructs `PlanarTFBridge`, rejects any attempt to redeclare `use_sim_time`, and confirms normal parameter initialization. Results:

```text
TEST_NODE_INIT_WITH_USE_SIM_TIME_OVERRIDE=PASS
TEST_NO_DUPLICATE_PARAMETER_EXCEPTION=PASS
```

Planar position, yaw conversion, zero Z, TF topology, topics, and QoS behavior were not changed.

