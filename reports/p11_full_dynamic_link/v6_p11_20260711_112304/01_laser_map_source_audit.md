# Laser Map Source Audit

FAST-LIVO source contains a `/Laser_map` publisher, but P10 real LIO-only replay produced zero `/Laser_map` messages. P11 therefore used `laser_map_source=REGISTERED_CLOUD_ACCUMULATOR`.

The accumulator consumed real FAST-LIVO `/cloud_registered` from the P10 derived bag and published:
- `/validation/fast_livo/laser_map`
- `/Laser_map`
- `/validation/fast_livo/laser_map_increment`
- `/validation/fast_livo/laser_map_status`

0.5x full replay results:
- `/Laser_map`: 833 messages
- `/validation/fast_livo/laser_map`: 832 messages
- final PCD: `/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p11_full_dynamic_link/v6_p11_20260711_112304/evidence/01_final_laser_map_0p5.pcd`
- final PCD points: 463145

Native FAST-LIVO `/Laser_map` remains not proven.
