# Planar TF Contract

Created `host_runtime/p13c/tools/p13c_planar_tf_bridge.py`. It subscribes `/aft_mapped_to_init`, publishes `/ground/odom`, and TF `map -> odom -> base_footprint` with x/y/yaw from localization and z=0, roll=0, pitch=0. It also publishes static `base_footprint -> base_link`.

Nav2 and explore_lite use `robot_base_frame=base_footprint`. FAST-LIVO original 3D output is not modified.
