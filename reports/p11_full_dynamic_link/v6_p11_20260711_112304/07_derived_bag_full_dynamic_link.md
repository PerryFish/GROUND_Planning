# Derived Bag Full Dynamic Link

Result: `PARTIAL`.

Passed stages:
- derived FAST-LIVO bag replayed
- cumulative `/Laser_map` generated continuously
- adapter processed full replay at 0.5x
- online `/map` and `/ground/map_2d` updated
- dynamic TF chain recorded

Blocked stage:
- safe Nav2 planner with 0.30 m footprint and `allow_unknown=false` did not pass due canonical map safety/coverage issues.

Full link bag evidence is the P11 adapter full replay bag:
`/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/derived_rosbags/rosbag2_v6_p11_adapter_full_0p5_20260711_112304`.
