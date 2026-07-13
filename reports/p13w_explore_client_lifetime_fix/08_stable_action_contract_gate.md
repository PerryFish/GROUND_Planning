# Stable Action Contract Gate

The gate polls up to 20 wall seconds, requires the global Guard server and Explore client, rejects namespaced endpoints, then requires three stable seconds with the same leaf PID/start ticks. It rechecks leaf and ROS node after stability before observation.
