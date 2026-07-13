# Host pipeline orchestrator

`host_runtime/p13d/p13d_run_host_pipeline.sh` was not created. Creating or using an all-stage runner while the latest smoke gate is failed would make premature full/raw promotion easier. It remains gated on `PASS_CLEAN_EXPLORE_SMOKE` evidence from the repaired host smoke.

