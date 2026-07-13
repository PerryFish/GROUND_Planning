# P13C4 interrupted workspace recovery

- Recovery started: 2026-07-12T14:26:25+08:00
- Resume state at entry: absent; recovery starts at `CHECKPOINT_00_WORKSPACE_INVENTORY`.
- Scope preserved: unrelated dirty-worktree files were not changed.

## Completed before interruption

- `host_runtime/p13c/p13c_common.sh` exists with an initial node-list helper, critical-node counter, duplicate probe, and action-server counter.
- `host_runtime/p13c/p13c_select_isolated_domain.sh` contains an initial runtime-domain reuse branch and `FORCE_NEW_DOMAIN` check.

## Partial or incorrect changes

- Common helpers use `set +e` / `set -e`, which mutates caller shell options.
- Duplicate probing counts all critical-node instances as duplicates and does not group full node names.
- Action probing converts every CLI failure into zero servers.
- Domain reuse writes an incomplete `domain_selection.env`, truncates `used_domains.txt`, suppresses probe stderr, and sources a potentially malformed runtime file.
- Domain reuse does not use the common checked helpers.

## Not started at recovery entry

- Clean smoke does not source the common helper and retains the fatal zero-match `grep` pipeline.
- Process-manager clean-state semantics remain `NO_MANIFEST` only.
- Root-cause-preserving ERR/EXIT/INT/TERM trap handling is absent.
- `DRY_RUN=1` is absent.
- `host_runtime/p13c/tests/` is absent.
- Required reports, evidence, package, and checksum are incomplete.

## Structural audit

- No visibly unterminated `if`/`fi`, function, or quote was found by line inspection.
- Formal `bash -n` results are recorded in `01_partial_change_and_syntax_audit.md`.
- `p13c_stop_owned.sh` is absent; ownership cleanup is currently implemented in `p13c_process_manager.sh`.
- `rg` is unavailable in this environment; subsequent text audits use `grep`.

