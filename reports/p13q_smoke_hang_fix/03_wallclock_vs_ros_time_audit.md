# Wallclock Versus ROS Time Audit

The old runner did not enter an elapsed-time loop; it used a fixed wall `sleep 260` after diagnostics. The observed hang occurred before that sleep in an unbounded ROS CLI call, so it was not directly caused by a ROS-time observation counter.

The replacement observation uses `date +%s` only. Its default bound is 180 wall seconds, heartbeat is 5 wall seconds, clock stall is measured with Python `time.monotonic()`, and total smoke timeout is 360 wall seconds. Freezing `/clock` cannot freeze these bounds.
