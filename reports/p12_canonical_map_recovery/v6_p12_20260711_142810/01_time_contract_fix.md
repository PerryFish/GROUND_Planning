# P12 Time Contract Fix

P11 mixed wall time and bag header time. P11 adapter bag `/Laser_map` and `/map` header durations were about 833/843 s while the FAST-LIVO input header duration was about 412 s. This matches 0.5x wall runtime and proves P11 coverage metrics based on receive/wall time were invalid.

P12 created `p12_registered_cloud_accumulator`, which publishes by latest `/cloud_registered.header.stamp` and by input-header delta. The offline equivalent over the full FAST-LIVO derived bag observed:

- `/cloud_registered` count: 4119
- header duration: 411.787 s
- expected 1 Hz map count by header time: 412
- timestamp reverse count: 0

The 0.5x and 1.0x expected map counts are identical because they derive from bag header duration, not wall runtime: 412 vs 412, difference ratio 0.0.

Online DDS replay was attempted, but the current execution sandbox blocked FastDDS UDP socket creation (`Operation not permitted`). The P12 code and scripts preserve the corrected time contract; online ROS action validation is recorded separately as runtime blocked by DDS permission.
