# P12 Targeted P11 Root-Cause Review

Scope: targeted review only of P11 canonical map, Nav2 planner, accumulator, logs, and validation scripts required by P12.

## Findings

P11 did not prove that the canonical map was intrinsically unplannable. It mixed several independent validation defects:

- TIME_DOMAIN_FAILURE: `p11_registered_cloud_accumulator.py` published `/Laser_map` using `self.create_timer()` and `self.get_clock().now()` without a script-level `use_sim_time=true` contract. The P11 0.5x replay produced about 833 map messages for a 425 s bag, matching wall runtime instead of bag time.
- MAP_QOS_FAILURE: P11 Nav2 logs show `/map` QoS incompatibility with the Nav2 static layer: `DURABILITY_QOS_POLICY`. Recorded bag playback of `/map` was not a valid main Nav2 input.
- LIFECYCLE_ORDER_FAILURE: P11 activated planner/costmap before live `/map` and `map->base_link` readiness, then logged repeated `Robot is out of bounds of the costmap!`.
- OFFLINE_VALIDATOR_FAILURE: `p11_extract_live_map_and_plan.py` changed the map before evaluating start validity with `grid[sy, sx] = 0`.
- NAV2_RUNTIME_FAILURE: `run_p11_nav2_dynamic_planner.sh` replayed `/map /tf /tf_static` at `--rate 20.0`, which is outside the P12 primary validation contract.
- MAP_GEOMETRY_FAILURE: P11 map had usable free cells but poor offline A* result: 14 candidates, 1 success. This must be re-evaluated after time/QoS/readiness fixes and configuration-space analysis.
- START_FOOTPRINT_FAILURE: P11 did not pair `/map` and `/ground/odom` by header time before evaluating the robot footprint and did not preserve the unmodified start cell.

## P11 Evidence Anchors

- Accumulator wall-time map stamp: `reports/p11_full_dynamic_link/v6_p11_20260711_112304/reproduction_scripts/p11_registered_cloud_accumulator.py`
- Nav2 20x replay: `reports/p11_full_dynamic_link/v6_p11_20260711_112304/reproduction_scripts/run_p11_nav2_dynamic_planner.sh`
- Offline start cell modification: `reports/p11_full_dynamic_link/v6_p11_20260711_112304/reproduction_scripts/p11_extract_live_map_and_plan.py`
- QoS and costmap readiness warnings: `reports/p11_full_dynamic_link/v6_p11_20260711_112304/logs/05_planner_server.log`
- P11 map metrics: `reports/p11_full_dynamic_link/v6_p11_20260711_112304/evidence/03_live_map_metrics.json`

## P12 Correction Strategy

P12 must first fix the replay time contract, map timestamp source, live `/map` QoS, lifecycle readiness, and start-footprint validator. Only after those corrections can a remaining failure be classified as canonical map geometry or configuration-space disconnection.

