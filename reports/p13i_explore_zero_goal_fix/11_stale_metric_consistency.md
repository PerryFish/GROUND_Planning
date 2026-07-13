# Stale metric consistency

The old guard duration was 180 seconds while the observation sleep was 260 seconds, so the guard naturally exited before cleanup and appeared as one stale manifest row. Its duration is now 600 seconds, allowing owned SIGINT cleanup.

Summary generation occurs after cleanup and reports pre-cleanup stale, cleanup stale entry, unexpected early exit, expected natural exit, and final stale counts from one consistent state.

