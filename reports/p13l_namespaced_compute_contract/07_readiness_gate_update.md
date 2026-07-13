# Readiness Gate Update

Planner readiness now requires exactly one server on `/p13c/compute_path_to_pose`, owned by `/p13c/planner_server`. `/compute_path_to_pose` may have zero servers.

Evidence records canonical FQN, expected and observed counts, observed server node, global alternative count and contract result. Simultaneous global and namespaced servers return code 54 with `DUPLICATE_COMPUTE_ACTION_CONTRACT`; multiple canonical servers return code 55.
