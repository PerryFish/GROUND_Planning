# Host rerun instructions

Run exactly one diagnostic clean smoke on the normal host:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping

P13I_DIAGNOSTIC=1 VISUAL=1 RATE=0.5 \
bash host_runtime/p13c/p13c_run_clean_smoke.sh \
2>&1 | tee /tmp/p13i_explore_diag_$(date +%Y%m%d_%H%M%S).log
```

Do not run full-derived or raw.

