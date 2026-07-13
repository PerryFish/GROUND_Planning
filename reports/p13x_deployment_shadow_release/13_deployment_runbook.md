# DEPLOYMENT_SHADOW_RUNBOOK

## Environment

Ubuntu 22.04, ROS 2 Humble, sourced runtime environment, isolated ROS domain, Fast DDS configuration and the frozen workspace installs are required.

## Derived mode

Run the supplied full-derived command. It plays the complete bag at rate 0.5, starts only mapping, TF, costmap, planner, Guard, Explore, recorder, monitor and optional RViz, and waits for natural bag completion.

## Live mode

Run the supplied live preflight first. Only after `P13X_LIVE_SENSOR_PREFLIGHT=PASS` may an operator invoke `p13x_run_deployment_shadow.sh --source live`; this starts no bag and uses existing sensor inputs.

## Observation

RViz should show the updating `/map`, TF and frontier markers. Confirm `full_derived_heartbeat.csv`, planner success rows and forwarded goal rows. Confirm `nonzero_cmd_vel_count=0` and no controller/BT navigator process.

## Stop and diagnosis

Ctrl+C invokes bounded cleanup. Locate the newest report under the selected report root, inspect `state/current_stage.env`, `state/latest_heartbeat.env`, `full_derived_summary.json`, process-stop metrics and the runner log. Failure classes in the summary identify the first broken contract.
