# Next host command

Only the repaired clean smoke is authorized:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping

VISUAL=1 RATE=0.5 \
bash host_runtime/p13c/p13c_run_clean_smoke.sh \
2>&1 | tee /tmp/p13c_clean_smoke_console.log
```

Do not run full-derived or raw until this command produces `PASS_CLEAN_EXPLORE_SMOKE` evidence.

