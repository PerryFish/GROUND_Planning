# Host rerun instructions

Run exactly one new clean smoke from a normal host terminal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping

VISUAL=1 RATE=0.5 \
bash host_runtime/p13c/p13c_run_clean_smoke.sh \
2>&1 | tee /tmp/p13c_clean_smoke_$(date +%Y%m%d_%H%M%S).log
```

Do not run full-derived or raw until the new unique report satisfies `PASS_CLEAN_EXPLORE_SMOKE`.

