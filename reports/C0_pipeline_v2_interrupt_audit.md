# C0 Pipeline V2 Interrupt Audit

Generated: 2026-07-01T10:55:00+08:00

has_int_trap=NO
has_term_trap=NO
has_exit_trap=NO
has_finalize_function=NO
ctrl_c_can_generate_summary=NO
ctrl_c_can_generate_package=NO

root_cause=The v2 pipeline only called analyze/export at the sequential tail of the script; Ctrl+C during launch, bounded waits, snapshot, repair, fallback, manual goal, or explore_lite skipped that tail because there was no INT/TERM/EXIT trap and no standalone finalizer.
