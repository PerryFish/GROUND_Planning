# Common helper fix

`p13c_common.sh` now preserves the caller's shell options and uses conditional command capture for ROS CLI return codes. Empty successful node output is treated as a valid graph, while a nonzero CLI result returns `FATAL_ROS2_NODE_LIST_FAILED` with evidence.

Critical-node instance counting and duplicate full-name counting are separate operations. The duplicate probe emits two numeric machine fields and records the ROS CLI rc and both counts. Action probing distinguishes an unavailable action from a genuine CLI failure and a successful server count.

Validation: `bash -n` passed; empty, single-name, and duplicated-name counter assertions passed under `set -euo pipefail`.

