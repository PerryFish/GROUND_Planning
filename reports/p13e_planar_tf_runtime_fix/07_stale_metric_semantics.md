# Stale metric semantics

Cleanup evidence retains the legacy `stale_pid_count` while adding:

- `expected_natural_exit_count`
- `unexpected_early_exit_count`
- `cleanup_stale_manifest_entry_count`
- `owned_process_clean_exit_count`
- `sigterm_required_count`

An early runtime death increments `unexpected_early_exit_count` at the liveness gate. A later missing PID in cleanup is separately counted as a stale manifest entry and no longer serves as the only diagnosis.

