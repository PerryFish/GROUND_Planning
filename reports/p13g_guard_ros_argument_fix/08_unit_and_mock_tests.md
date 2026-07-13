# Unit and mock tests

- Guard Python compilation: PASS
- Guard argument tests: 4 PASS
- Required ROS-argument preservation assertions: PASS
- Absolute action-name assertions: PASS
- Invalid application option rejection: PASS
- Existing first-start suite: 14 PASS, 0 FAIL
- Runtime liveness suite: 5 PASS, 0 FAIL
- P13C dry-run: PASS
- Bash syntax checks: PASS
- Shellcheck: NOT_AVAILABLE

`p13c_guard_start_probe.sh` was created for normal-host node/action initialization verification but was not run in the Codex DDS sandbox.

