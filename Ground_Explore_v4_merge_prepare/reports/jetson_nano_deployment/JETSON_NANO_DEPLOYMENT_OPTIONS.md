# Jetson Nano Deployment Options

## Option A: Jetson Nano Runs All ROS2 Humble Nodes

Advantages:

- Single-machine deployment.
- Simple wiring and process ownership.
- User has confirmed ROS2 Humble exists on Nano.

Disadvantages:

- Jetson Nano performance is limited.
- Stereo depth plus SLAM plus Nav2 plus explore_lite can be too heavy.
- RViz is not recommended on Nano for long sessions.
- Compilation and runtime can be slow.

Best fit:

- Small map.
- Low speed.
- 2D LiDAR and 2D SLAM.
- No heavy stereo depth processing.

## Option B: Jetson Nano Runs Sensors/Base; Ubuntu Host Runs SLAM/Nav2/explore/RViz

Advantages:

- Most recommended first-stage route.
- Jetson load remains low.
- Host PC has better CPU/RAM/GPU.
- RViz runs on host PC.
- Current Ground_Explore_v4 host environment is preserved.

Disadvantages:

- Depends on network stability.
- DDS discovery and multicast/unicast behavior must be configured.
- Time sync must be correct.

Best fit:

- First real robot sensor-only and planning dry-run validation.
- Early debugging and parameter tuning.
- Stereo camera recording or visualization while heavy compute stays on host.

## Option C: Jetson Nano Runs Sensors plus SLAM/Nav2; RViz Runs Remotely

Advantages:

- Closer to independent real robot operation.
- Avoids local RViz load.
- Good intermediate deployment target.

Disadvantages:

- Debugging is harder than host-based planning.
- Performance boundary must be measured carefully.
- Stereo depth may still overload Nano.

Best fit:

- After sensor/base drivers, TF, odom, and safety chain are stable.
- Small maps and conservative speed.

## Option D: Upgrade To Jetson Orin Nano Or NUC Later

Advantages:

- Better long-term engineering target.
- More suitable for stereo depth, perception, mapping, planning, and logging on one machine.
- More headroom for future autonomy.

Disadvantages:

- Additional hardware cost and migration work.

## Recommendation

First stage: Option B.

Second stage: Option C.

Option A should be used only after performance validation proves it is stable.

Option D is the recommended long-term hardware direction if the project moves beyond low-speed 2D LiDAR validation.

