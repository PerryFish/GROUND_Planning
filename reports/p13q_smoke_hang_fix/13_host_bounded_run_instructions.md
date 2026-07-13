# Host Bounded Run Instructions

Use only the command in the final machine summary. It combines the internal 360-second watchdog with an external 420-second INT/TERM bound. It prints the actual runner rc from `PIPESTATUS[0]` and requires no manual watch.

Do not run full-derived or raw until this bounded clean smoke passes.
