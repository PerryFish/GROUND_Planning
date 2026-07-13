# Last Stage And Blocking Command

After `VERIFY_EXPLORE_ALIVE`, node info and parameter-list evidence were written. `explore_runtime_params.txt` was then created at zero bytes and no later diagnostic evidence appeared.

The exact blocker was the first command in `p13c_capture_explore_params`:

```text
ROS2CLI_DISABLE_DAEMON=1 ros2 param get /p13c/explore_lite use_sim_time
```

At run time this was function line 137, called from old runner line 380. It had no timeout. The next expected stage was explore diagnostics followed by `WAIT_FRONTIER`; neither was reached.
