# Explore Action Runtime Contract

Old runtime evidence proves the client expanded to `/p13c/navigate_to_pose`, while the guard served `/navigate_to_pose`. Source had no `navigate_action_name` parameter and called unbounded `wait_for_action_server()`.

Minimal interface fix:

- declare `navigate_action_name`, default `/navigate_to_pose`;
- runner passes `-p navigate_action_name:=/navigate_to_pose`;
- client is created from that absolute parameter;
- action wait is bounded to 10 seconds;
- `explore_lite` was rebuilt with `--symlink-install`.

Build and install resolve to the same binary hash `0ad23cee4b9dc2fc8e3ca946eadd141626f3be053256316fa4cf82b990da8d49`. Before observation, runtime action info must show one global guard server, at least one global explore client, and zero namespaced clients/servers, otherwise it fails fast.
