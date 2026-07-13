# Partial change and syntax audit

Audit time: 2026-07-12T14:29:00+08:00

| Script | `bash -n` rc | Result |
|---|---:|---|
| `p13c_common.sh` | 0 | syntax complete, behavior incomplete |
| `p13c_select_isolated_domain.sh` | 0 | syntax complete, behavior incomplete |
| `p13c_run_clean_smoke.sh` | 0 | syntax complete, old pipefail bug remains |
| `p13c_process_manager.sh` | 0 | syntax complete, clean-state semantics incomplete |
| `p13c_env.sh` | 0 | syntax complete |

No unterminated conditional, function, or quote was found. No syntax repair was required. The partial edits are preserved and will be corrected in place.

