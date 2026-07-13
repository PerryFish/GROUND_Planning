# Duplicate Graph Audit

P13C preflight checks `/p13c` critical nodes before launch and fails if any already exist. Runtime scripts restart the ros2 daemon inside the selected domain and require duplicate_critical_node_count=0 before starting.

Online duplicate publisher counts are collected by host smoke/full scripts. Current Codex session did not run online graph because DDS socket probe failed.
