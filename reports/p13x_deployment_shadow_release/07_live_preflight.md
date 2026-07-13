# Live Preflight

`p13x_live_sensor_preflight.sh` checks ROS environment, publisher presence, nonempty frames, advancing timestamps, input rates, timestamp delta and map-to-base TF. It must print `P13X_LIVE_SENSOR_PREFLIGHT=PASS` before live shadow starts.
