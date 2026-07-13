# Deployment Shadow Runner

`p13w_run_deployment_shadow.sh` is prepared for use only after clean smoke passes. It delegates to the bounded clean runner with RViz, heartbeat, stale-domain checks and cleanup. Controller, real BT control and nonzero cmd_vel remain disabled.
