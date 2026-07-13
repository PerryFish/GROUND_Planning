# P7A0 End-To-End Exploration Feasibility Audit

Current loop by segment:

| Segment | Current State | Verdict |
|---|---|---|
| localization/pose | fake executor or external odom/TF | not independent localization |
| PointCloud2 | synthetic, bridge, or recorded processed cloud | usable but raw sensor chain unproven |
| map-frame transform | backend transforms or drops non-map frames | correct policy, real TF unproven |
| occupied/free/unknown/frontier | occupied real/proxy; free/frontier mostly synthetic proxy | partial |
| Air/Ground candidate | implemented wrapper scoring | synthetic validated |
| selected goal | implemented | synthetic/limited bag |
| active path | implemented `nav_msgs/Path` | geometric only |
| executor/controller | fake executor only | real execution missing |
| robot motion | fake motion only | real closed loop missing |
| new observation | synthetic reveal; bag replay is passive | real exploration loop missing |
| map growth | synthetic and limited bag occupied growth | no real live growth validation |

HOLD mode publishes an empty active path and fake executor stops when configured; it does not command a real stop to hardware. Planners use latest map/status topics but stale map/path handling is only local heuristic. Goal arrival is fake-executor distance-based; unreachable goals use blacklist/stale/no-progress heuristics. Exploration completion, return-home, localization loss response, sensor loss response, map saturation behavior, and safety-certified mode switching are not production ready.

exploration_loop_synthetic=PASS
exploration_loop_real_bag=PASS_PARTIAL_HISTORICAL_NOT_RUN_THIS_STAGE
exploration_loop_real_live=NOT_RUN
exploration_loop_real_control=NOT_RUN
exploration_feasibility=PASS_SYNTHETIC_CLOSED_LOOP_REAL_DATA_UNVALIDATED
