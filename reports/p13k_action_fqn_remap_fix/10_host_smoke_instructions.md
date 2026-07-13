# Host Smoke Instructions

After both host probes pass, run one diagnostic clean smoke:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
P13I_DIAGNOSTIC=1 VISUAL=1 RATE=0.5 \
bash host_runtime/p13c/p13c_run_clean_smoke.sh \
2>&1 | tee /tmp/p13k_action_remap_smoke_$(date +%Y%m%d_%H%M%S).log
```

Do not advance to full-derived or raw until the new online clean smoke passes.
