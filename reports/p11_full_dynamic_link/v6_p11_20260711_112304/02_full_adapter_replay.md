# Full Adapter Replay

Result: `PASS_WITH_WARNINGS`.

P11 fixed P10's fixed sleep by waiting for `ros2 bag play` to exit and then flushing recorder and nodes.

1.0x replay:
- `/ground/odom`: 4119
- `/bimodal/map_3d/local_registered`: 3831
- local registered coverage: 0.9300801165331392
- result: PARTIAL, below 0.95 local cloud coverage.

0.5x replay:
- `/ground/odom`: 4119
- `/bimodal/map_3d/local_registered`: 4118
- `/bimodal/map_3d/pointcloud`: 834
- `/map`: 844
- local registered coverage: 0.9997572226268512
- output duration coverage ratio: 1.9834764644662164

Conclusion: full adapter replay passes at 0.5x with throughput warning. Offline 1.0x replay is not fully reliable for local cloud delivery in this environment.
