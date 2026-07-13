# `set -e` / `pipefail` root cause

The original startup assignment embedded `ros2 node list | grep ... | wc -l` under `set -euo pipefail`. On a valid empty graph, `ros2 node list` returned zero and `grep` returned one. Pipefail propagated the zero-match status through command substitution, so `set -e` exited during `INITIAL_DUPLICATE_NODE_PROBE`. The EXIT cleanup then ran before a manifest existed and printed `NO_MANIFEST`, obscuring the actual cause.

The repaired flow captures the ROS CLI return code directly, treats rc 0 plus empty stdout as a clean graph, and performs counting with awk helpers that always emit numeric zero for no matches.

