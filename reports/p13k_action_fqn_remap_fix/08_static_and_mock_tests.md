# Static And Mock Tests

- action_remap_static_tests: PASS, including strict namespaced-not-global behavior
- action_parser_tests: PASS, inline 0/1/2, block format, not-found and CLI failure preservation
- first_start_mock_tests: PASS, 14/14
- runtime_gate_mock_tests: PASS, 5/5
- guard_tests: PASS, 4 unittest cases and all named argument/action assertions
- functional_exit_code_tests: PASS, 3/3
- P13C dry-run: PASS
- bash syntax: PASS for `host_runtime/p13c/*.sh`, `host_runtime/p13k/*.sh`, and P13K tests
- shellcheck: NOT_AVAILABLE; no installation attempted

No DDS online probe or smoke was run.
