# Ground Explore V1 Known Issues and Next Steps

## Known Issues

### Replanning Speed

Replanning speed is not fast enough yet. The robot can continue exploration, but recovery from difficult frontier goals is not as quick as desired.

### Occasional Stuck States

The robot can occasionally get stuck. User observation confirms it can later replan and continue, but the delay should be measured in a longer baseline run.

### Nav2 Planning Failures Need Quantification

The smoke logs include some Nav2 planning warnings such as failed path generation for specific goals. This is not optimized in the baseline. A 900s metrics run should quantify frequency, recovery delay, and final exploration coverage.

## What Not To Do in This Baseline

Do not directly optimize m-explore goal selection or Nav2 parameters in this baseline branch. This branch is for archival reproducibility of the current working version.

## Recommended Next Steps

### V1B: 900s Long-Run Metrics

Collect:

- map coverage over time
- frontier marker count over time
- goal success/failure count
- `failed to create plan` count
- time spent stuck
- replanning latency
- return-to-origin result

### V1C: Nav2 Costmap and Recovery Optimization

Tune recovery behavior, costmap inflation, footprint, planner tolerances, and behavior tree recovery timing after V1B metrics exist.

### V1D: Frontier Goal Selection and Replanning Speed

Improve goal selection and blacklist/retry behavior after measuring where replanning delays originate.

### V2: Real Ground Vehicle Model and Interfaces

Replace TurtleBot3 simulation with the real ground vehicle model and a safe command interface. Hardware integration must remain separate from this simulation baseline.
