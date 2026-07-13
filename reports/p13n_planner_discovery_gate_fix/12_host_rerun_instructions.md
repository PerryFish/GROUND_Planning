# Host Rerun Instructions

Run only the diagnostic clean smoke command from the machine summary. It sets node timeout 30 s, lifecycle timeout 45 s and a 15-second failure observation window.

The script automatically captures graph snapshots. No separate `watch` command is required. Do not advance to full or raw until the smoke passes.
