# SIGINT And Cleanup Fix

SIGINT now writes `USER_INTERRUPTED`, result `INTERRUPTED`, and preserves main rc 130. A watchdog-generated timeout is distinguished by its marker file.

Cleanup is bounded by `CLEANUP_TIMEOUT_SEC` (default 30). Internal `echo | tee` pipelines were removed from the process manager, eliminating the observed SIGPIPE-derived cleanup rc 141. The original main rc remains authoritative.
