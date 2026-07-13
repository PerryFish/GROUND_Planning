# P13 Host Preflight

report_dir=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping/reports/p13_host_online_runtime/v6_p13_20260711_163719
root=/home/nuaa/ZHY/Ground_Explore_v6_merge_Mapping
ros_domain_id=186
rmw=rmw_fastrtps_cpp

- ros_humble: PASS
- rosbag_fast_livo: PASS
- rosbag_source: PASS
- fast_livo_setup: PASS
- merge_setup: PASS
- explore_setup: PASS
- p12_projector: PASS
- nav2_planner: PASS
- nav2_lifecycle: PASS
- explore_lite: PASS
- disk_space: PASS
- residual_p13_pid_manifest: PASS
- dds_socket: FAIL
dds_socket_probe_result=CODEX_RESTRICTED_SANDBOX
selected_rmw=
ros_domain_id=186
ros_localhost_only=1
execution_environment=CODEX_RESTRICTED_SANDBOX
host_execution_required=YES
HOST_PREFLIGHT=FAIL failures=1
