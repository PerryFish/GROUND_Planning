# V6-P2-CONTRACT-AUDIT

status: PASS_WITH_WARNINGS

## Actual V6 Runtime Contract

| node/package | inputs | outputs | notes |
|---|---|---|---|
| `bimodal_map_adapter/map3d_adapter_node` | `/cloud_registered`, `/Laser_map`, `/aft_mapped_to_init`, `/path`, `/map_status`, `/planning/esdf_map` | `/bimodal/map_3d/local_registered`, `/bimodal/map_3d/pointcloud`, `/bimodal/map_3d/occupied`, `/bimodal/map_3d/status`, `/bimodal/localization/pose` | `/map_status` callback only updates status; map output is driven by cloud callbacks. |
| `ground_mapping_bridge/ground_tf_bridge_node` | `/aft_mapped_to_init` as `nav_msgs/msg/Odometry` | `/ground/odom`, `/odom`, TF | hard type contract does not match bag `/localization/pose`. |
| `ground_3d_projection/ground_3d_projection_node` | `/bimodal/map_3d/local_registered`, `/bimodal/map_3d/pointcloud`, `/ground/odom` | `/map`, `/ground/map_2d`, `/ground/projection_status` | blocked when adapter/odom absent. |
| `localization_status_monitor` | `/ground/odom`, `/aft_mapped_to_init`, `/map_status`, `/gnss/anomaly` | diagnostics and `explore/resume` | monitor only. |

## FAST-LIVO Contract

V6 contains topic contract config for FAST-LIVO output, but does not contain a FAST-LIVO package or launch capable of consuming `/livox/lidar` raw `CustomMsg`.

`/aft_mapped_to_init` expected by V6 adapter/bridge: `nav_msgs/msg/Odometry`.

Bag actual available pose-like topic: `/localization/pose` as `geometry_msgs/msg/PoseStamped`.

## map_status

`/map_status` is subscribed by adapter and localization monitor. Source review shows it is a status/diagnostic input, not a hard gate for cloud forwarding. Missing `/map_status` alone would be `PASS_WITH_WARNINGS`, but this bag also lacks the required cloud and odometry inputs.

## TF Ownership

Bag has no `/tf` or `/tf_static`. V6 bridge would own:

- canonical `bimodal/map -> ground/odom -> ground/base_link -> ground/base_footprint`
- compatibility `map -> odom -> base_link -> base_footprint`

It can only publish dynamic odom TF after receiving `/aft_mapped_to_init`.

## Evidence

- `evidence/02_v6_contract_grep.txt`
- `evidence/02_bimodal_map_adapter_source_excerpt.py`
- `evidence/02_ground_tf_bridge_source_excerpt.py`
- `evidence/02_ground_3d_projection_source_excerpt.py`
