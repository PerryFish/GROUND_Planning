# Blocking ROS CLI Inventory

One blocking command is proven: the first explore `ros2 param get`. Other evidence captures, node/action helpers and lifecycle graph queries also lacked a uniform outer timeout and were latent risks.

Fixes:

- parameter gets: 3 seconds
- evidence captures and graph/action queries: 5 seconds
- lifecycle transitions: 10 seconds
- offline bag info: 30 seconds
- tf/topic probes remain additionally bounded

Evidence files label `DATA_RECEIVED`, `COMMAND_TIMEOUT`, or `COMMAND_FAILED`. Managed long-running node, bag-play and bag-record commands remain under the process manager and are not diagnostic CLI calls.
