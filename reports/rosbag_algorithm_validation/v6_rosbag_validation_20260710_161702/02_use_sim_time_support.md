# use_sim_time

status: PASS_WITH_WARNINGS

V6 Python nodes rely on standard ROS 2 parameters and accept `use_sim_time` through launch parameter injection. Existing V6 launch defaults are mixed (`false` in several validation launch files), so this validation explicitly passed `use_sim_time:=true` during replay probes. No FAST-LIVO node exists in V6 to audit for sim-time support.
