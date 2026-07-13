# ROS Domain Isolation

Created `host_runtime/p13c/p13c_select_isolated_domain.sh`. It scans `/proc/[pid]/environ` for ROS processes and chooses an unused domain in 190-220. Current selection: ROS_DOMAIN_ID=190.

All P13C scripts source `host_runtime/p13c/state/runtime.env`. P13C no longer defaults to 186.
