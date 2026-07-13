# map_status Dependency

status: PASS_WITH_WARNINGS

`map3d_adapter_node.map_status_cb()` only stores status and publishes diagnostics. Cloud output callbacks do not require `/map_status`. Missing `/map_status` is therefore not the primary blocker.
