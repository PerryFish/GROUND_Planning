# explore_lite log assessment

The costmap constructor progressed past `Waiting for costmap to become available, topic: /map`, proving receipt of a full map. It then blocked in `move_base_client_->wait_for_action_server()` and never reached timer creation or the initial `makePlan()` call.

The “Connected to move_base nav2 server” line appeared only after SIGINT, immediately followed by invalid-context exceptions. It is not evidence of a usable connection. Frontier-cycle count, candidate count, and goal attempts were all zero because construction never completed.

Primary root cause: `BLOCKED_BY_NAVIGATE_ACTION_CONTRACT` caused by a remap match that did not match the source's relative action name.

