# Latest run freshness audit

Audit time: 2026-07-12 15:09 +0800.

The console `/tmp/p13c_clean_smoke_console.log` was created at 14:55:17 and last modified at 14:59:32. The newest online report is `v6_p13c_smoke_20260712_145517`, created at 14:55:17. There is no later online report after the planar-TF source fix.

The 14:55 directory was unique when created and was not overwritten. `LATEST_REPORT_PATH.txt` still points to it only because no newer online run updated the pointer. Neither `runtime.env`, domain state, nor another state file defines `REPORT_DIR`. The repeated `145517` output is old console evidence being shown again, not a new command reusing the directory.

The runner now allocates names with nanoseconds and PID, for example `v6_p13c_smoke_20260712_152243_746708526_3`, and refuses an explicitly supplied report path that already exists.

