# Topic Progress Classification

Heartbeat deltas separate data and display state:

- bag completed and upstream stopped: `BAG_PLAYBACK_COMPLETED_BEFORE_SMOKE_PASS`;
- clock stalls while bag remains alive: `CLOCK_STALLED_WHILE_BAG_PROCESS_ALIVE`;
- clock/data continue but frontier remains zero: `EXPLORE_FRONTIER_PIPELINE_STALLED`;
- frontier exists but raw goal remains zero: `EXPLORE_GOAL_SELECTION_STALLED`;
- raw goals exist but no forwarding/path: `NAVIGATE_ACTION_CLIENT_CONNECTION_FAILED` or functional acceptance failure.

RViz appearance alone is never used as functional evidence.
