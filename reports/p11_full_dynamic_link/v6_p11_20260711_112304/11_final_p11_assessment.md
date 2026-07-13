# Final P11 Assessment

Overall result: `BLOCKED_BY_INVALID_CANONICAL_MAP`.

P11 fixed the P10 map-adapter replay gaps but did not reach safe full dynamic planner/explore acceptance.

Answers:
1. Laser_map source: `REGISTERED_CLOUD_ACCUMULATOR`.
2. Laser_map continuous: YES, 833 messages at 0.5x.
3. Adapter processed full 412 s: YES at 0.5x; 1.0x has local cloud throughput warning.
4. Ground odom coverage: 1.0.
5. Global map3d output count: 834.
6. Canonical map source: adapter online `/map` from accumulated `/Laser_map`.
7. Canonical map online update: YES, 844 messages.
8. static map→base_link cancelled: YES.
9. Dynamic TF success ratio: 1.0.
10. Footprint: conservative 0.30 m radius; real dimensions missing.
11. Inflation layer configured: YES in P11 params; runtime param dump was not obtained because planner run was blocked by map QoS/costmap readiness.
12. allow_unknown=false: configured and tested; did not pass.
13. Planner goal count: 14.
14. Planner success rate: 0.07142857142857142.
15. All paths saved: offline path files saved; Nav2 action path files not produced due blocked run.
16. Footprint collision path count: 1.
17. Unknown crossing path count: 0.
18. Out-of-bounds path count: 0.
19. Explore raw occupied goals: 6.
20. Explore forwarded occupied goals: 0.
21. Relocations/rejections: 7 / 10.
22. True explore churn: NOT_PROVEN_ONLINE.
23. Shadow timeout: NOT_RUN_ONLINE_GUARD.
24. Nonzero cmd_vel: 0 observed; no controller was started.
25. Derived bag full dynamic result: PARTIAL, blocked at safe planner/map.
26. Raw bag end-to-end: NOT_RUN because derived safe planner/map stage blocked.
27. Ready for real vehicle sensor-only: PARTIAL. Mapping/adapter/TF can move to sensor-only observation, but Nav2/explore safety must not connect to motion until canonical map safety is fixed.
