# Domain reuse fix

The selector safely parses and validates the existing runtime file without sourcing it. A valid domain in 190-220 is probed with the daemon disabled. Probe rc 0 and zero P13C critical nodes reuses the domain even when the graph is empty or contains unrelated nodes.

New selection is limited to missing/corrupt/out-of-range runtime state, failed probes, residual P13C nodes, or `FORCE_NEW_DOMAIN=1`. The selection evidence records previous and selected IDs, result, force request, probe rc, critical instance count, and duplicate-name count.

