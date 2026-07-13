# Reproducibility

Result: `PASS_WITH_WARNINGS`.

Re-run scope:
- Deterministic projection/A* generation from the P10 derived FAST-LIVO bag.
- Nav2 planner-only on the same generated map and goal set.

Projection reproducibility: PASS.
Nav2 reproducibility: PASS_WITH_WARNINGS.

Run comparison is saved in `evidence/11_run_comparison.csv`.

Warnings:
- Full FAST-LIVO 412 s replay was completed once in P10. The reproducibility rerun used the derived output bag rather than recomputing FAST-LIVO end to end a second time, to avoid unnecessary long runtime in this constrained environment.
