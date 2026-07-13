# Clean smoke integration

The clean smoke runner now sources `p13c_common.sh`, treats an empty successful ROS graph as clean, separates residual critical nodes from duplicated critical names, and propagates a real `ros2 node list` failure. The old `ros2 node list | grep | wc -l` assignment is removed.

The script establishes its report directory before domain/probe work, emits explicit stage markers, initializes the process manifest, and contains a non-ROS dry-run branch that crosses the former failure point.

Validation: `bash -n` passed and the dangerous duplicate-probe pipeline is absent.

