# Process liveness gate

Every critical startup now has a 2-second default verification gate. It checks the manifest PID and start ticks, fatal traceback patterns, and the exact ROS node name where applicable. Recorder and bag playback use process/log checks because their CLI node names are not stable contracts. RViz is checked separately and records `visual_result` without converting a visual-only failure into false algorithm failure.

Early failure prints `PROCESS_DIED_EARLY`, the role, captured exit code, log path, and last 50 log lines. Planner, guard, and explore receive the same checks.

Mock results: alive gate pass, early exit detected with rc 7, bridge log surfaced, unique directory pass, and old report preserved.

