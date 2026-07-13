# Cmd Vel Safety

P13 host runtime starts `p13_cmd_vel_monitor.py` before planner/explore validation. It monitors `/cmd_vel`, `/cmd_vel_nav`, `/cmd_vel_smoothed`, and `/cmd_vel_safe`.

This Codex run did not start online validation nodes after DDS probe failure. nonzero_cmd_vel_total_count=0.
