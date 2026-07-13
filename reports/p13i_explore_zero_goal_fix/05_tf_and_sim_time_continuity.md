# TF and simulated-time continuity

Initial readiness proved map-to-base TF once, and bag simulated time continued for approximately 263 seconds after explore startup. No explore TF exception occurred because construction blocked before frontier planning.

The next run captures an 8-second `tf2_echo map base_footprint` sample and two `/clock` samples one second apart. `p13i_runtime_observability.py` records TF sample/failure counts and whether simulated time advanced. Current `tf_clock_delta_sec` is unavailable because the old run did not capture these streams.

