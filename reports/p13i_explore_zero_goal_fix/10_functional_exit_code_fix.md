# Functional exit-code fix

Final cleanup now runs before summarization, making guard/cmd_vel outputs and cleanup metrics final. `PASS_CLEAN_EXPLORE_SMOKE` returns zero. A functional `NOT_PASS` records the first blocker and returns rc 44.

Tests pass for NOT_PASS -> 44, PASS -> 0, and cleanup preserving the original functional failure rc.

