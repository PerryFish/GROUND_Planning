# Source versus runtime file

The old manifest command was:

```text
python3 /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/host_runtime/p13c/tools/p13c_planar_tf_bridge.py --ros-args -r __ns:=/p13c -r __node:=ground_tf_bridge -p use_sim_time:=true
```

The executable is `/usr/bin/python3.10`; the Python runtime file and modified source file are the same direct file: `host_runtime/p13c/tools/p13c_planar_tf_bridge.py`. SHA-256 is `f28f3b9a5e4fa64af0a6df45efdec9c26ddff9b689e0de539c7f073cedad9b8f` for both source and runtime.

There is no installed copy for this P13C bridge. `merge_mapping_ws/src/ground_mapping_bridge/ground_mapping_bridge/ground_tf_bridge_node.py` is a different node and was not invoked. No stale overlay or colcon install caused the failure.

