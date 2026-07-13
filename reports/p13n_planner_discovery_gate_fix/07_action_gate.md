# Action Gate

The action stage keeps the online-validated P13L contract:

- expected action: `/p13c/compute_path_to_pose`
- expected server count: 1
- expected server node: `/p13c/planner_server`
- global alternative `/compute_path_to_pose`: 0 servers

Ordinary timeout is `COMPUTE_ACTION_DISCOVERY_TIMEOUT`; duplicate and wrong-server classifications remain distinct. The contract was not changed.
