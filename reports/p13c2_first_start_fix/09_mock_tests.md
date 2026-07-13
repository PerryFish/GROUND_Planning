# Mock tests

Command: `bash host_runtime/p13c/tests/test_p13c_first_start.sh`

Result: 14 passed, 0 failed. The suite uses a temporary mock `ros2` executable and never contacts DDS. It verifies all required empty/non-P13C/single/duplicate/failure graph cases, action unavailable/fatal/server-count classification, process-manager clean states, stale PID handling, domain reuse and force-new behavior, EXIT root-cause preservation, and dry-run progression.

Full output: `evidence/mock_tests.log`.
