#!/usr/bin/env bash
set -euo pipefail

ROOT=${ROOT:-/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping}
REPORT_DIR=${REPORT_DIR:-$ROOT/reports/p12_canonical_map_recovery/v6_p12_20260711_142810}

cat <<'EOF'
P12 intended online Nav2 readiness order:
1. Start ground_tf_bridge_node, p12_registered_cloud_accumulator, p12_ground_raytrace_projector.
2. Start ros2 bag play with --clock at 0.5x or 1.0x, replaying /aft_mapped_to_init and /cloud_registered only.
3. Wait for /clock.
4. Wait for live /map from p12_ground_raytrace_projector.
5. Wait for map->base_link TF from ground_tf_bridge_node.
6. Run p12_online_map_probe and require 0.30 m footprint state FREE.
7. Configure planner_server lifecycle.
8. Activate planner_server lifecycle.
9. Confirm /map QoS is RELIABLE + TRANSIENT_LOCAL and no QoS incompatibility warning.
10. Send ComputePathToPose goals with use_start=false.

In this execution environment the online DDS participant failed with socket permission errors:
FastDDS UDPv4Transport Error creating socket: Operation not permitted.
Therefore online Nav2 action and explore action are recorded as NOT_RUN_BLOCKED_BY_DDS_SOCKET_PERMISSION in P12.
EOF
