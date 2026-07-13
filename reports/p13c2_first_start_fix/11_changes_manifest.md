# Changes manifest

## Runtime control-flow files

- `host_runtime/p13c/p13c_common.sh` - checked ROS graph/action helpers and exact duplicate-name counting.
- `host_runtime/p13c/p13c_run_clean_smoke.sh` - safe startup probe, stage-aware traps, and non-ROS dry-run.
- `host_runtime/p13c/p13c_process_manager.sh` - clean manifest states, format validation, and ownership-safe stopping.
- `host_runtime/p13c/p13c_select_isolated_domain.sh` - validated domain reuse and force-new selection evidence.
- `host_runtime/p13c/p13c_preflight.sh` - common helper integration for safe graph probing.
- `host_runtime/p13c/tests/test_p13c_first_start.sh` - 14 temporary mock-based assertions.

## SHA-256

```
019500b5351d441c480a03db4a98e1484ff6b5a402de6bba0932fc452ed44802  host_runtime/p13c/p13c_common.sh
df9504601bd9536c64d38cc256b5ebe4262bb6cac26e4a1b92fff558a72ce08e  host_runtime/p13c/p13c_select_isolated_domain.sh
88c026bd82c544ac02946ec77e1f3a6333890c977fb6e0e6dcf0f9445ee30413  host_runtime/p13c/p13c_run_clean_smoke.sh
956cf0500a4f1a8259791c12b0ee60326584180d488cb494964c41e56d539fb9  host_runtime/p13c/p13c_preflight.sh
008f8d00923ce0ef8fe9c348838da43f16770a80b5943e224e04824fec3fade5  host_runtime/p13c/p13c_process_manager.sh
917114af63335edb6390fcca5857519166cbd31e1fcfd8b2c2381bb1868160a2  host_runtime/p13c/tests/test_p13c_first_start.sh
```

No FAST-LIVO, mapping, planar-TF algorithm, Nav2 algorithm/parameters, explore algorithm, robot geometry, or ROS contract file was modified.
