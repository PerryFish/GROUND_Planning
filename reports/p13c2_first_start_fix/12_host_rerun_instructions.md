# Host rerun instructions

Run the online smoke only from the normal host terminal:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping

VISUAL=1 RATE=0.5 \
bash host_runtime/p13c/p13c_run_clean_smoke.sh \
2>&1 | tee /tmp/p13c_clean_smoke_console.log
```

Use a new domain only when the normal run reports a failed existing-domain probe or residual P13C graph:

```bash
cd /home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping

FORCE_NEW_DOMAIN=1 VISUAL=1 RATE=0.5 \
bash host_runtime/p13c/p13c_run_clean_smoke.sh \
2>&1 | tee /tmp/p13c_clean_smoke_console.log
```

The Codex DDS sandbox did not run or claim an online smoke, full-derived, or raw end-to-end result.

