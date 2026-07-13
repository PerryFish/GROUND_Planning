# Map QoS Runtime

P13 host scripts use the P12 projector, whose `/map` publisher is configured as RELIABLE + TRANSIENT_LOCAL + KEEP_LAST depth 1.

Runtime `ros2 topic info /map --verbose` is performed by `p13_run_derived_online.sh` on the host and saved to `evidence/map_qos_runtime.txt`. It was not run here because DDS socket probe failed.
