# Exit trap preservation

The clean smoke runner records `CURRENT_STAGE`, `LAST_COMPLETED_STAGE`, and ERR details. Its EXIT handler saves the incoming status before disabling recursive traps, invokes owned-process cleanup conditionally, writes `evidence/exit_status.env`, and exits with the original main-flow status. INT and TERM have separate handlers and conventional status codes.

Behavioral root-cause preservation is exercised by the mock suite and dry-run validation later in this recovery.

