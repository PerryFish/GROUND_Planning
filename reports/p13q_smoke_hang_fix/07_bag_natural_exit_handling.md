# Bag Natural Exit Handling

The observation loop distinguishes `ALIVE`, `COMPLETED` (exit code 0), and failed exit. If bag playback completes before smoke success, it allows at most five wall seconds for trailing messages, writes completion wall time, returns `BAG_PLAYBACK_COMPLETED_BEFORE_SMOKE_PASS`, summarizes and cleans up.

Process-manager cleanup records a completed bag as `EXPECTED_NATURAL_EXIT`, not stale or unexpected early exit.
