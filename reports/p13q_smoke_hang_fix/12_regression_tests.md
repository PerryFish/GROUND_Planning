# Regression Tests

- P13Q wallclock supervisor: PASS, 18/18
- P13N planner readiness: PASS, 14/14
- P13L action contract: PASS, 14/14
- P13P tests: NOT_PRESENT
- first-start: PASS, 14/14
- runtime gate: PASS, 5/5
- guard tests: PASS
- action parser: PASS
- functional exit tests: PASS, 3/3
- P13C dry-run: PASS
- bash syntax: PASS
- P13Q Python compile: PASS
- shellcheck: NOT_AVAILABLE
- explore_lite build: PASS
- explore_lite gtest: PASS, 1/1

Package-wide explore_lite lint remains non-green due to pre-existing launch flake8, full-package formatting divergences and unavailable online XML schema. No unrelated lint rewrite was made.
