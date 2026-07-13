# Process Manager Fix

Created `host_runtime/p13c/p13c_process_manager.sh`. Manifest format is TSV and records role, wrapper_pid, child_pid, process_start_ticks, parent_pid, full_cmdline, executable, report_dir, and ros_domain_id. Stop order is explore_lite, explore goal guard, planner client, planner_server, bag play, bag record, raytrace projector, planar TF bridge, runtime monitor, cmd_vel monitor. It validates PID starttime, domain, and report_dir before signaling. No pkill or killall is used.
