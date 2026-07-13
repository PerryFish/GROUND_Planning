# Live Sensor Contract

Live mode consumes existing `/cloud_registered` and `/aft_mapped_to_init` inputs and does not invoke `ros2 bag play`. No synthetic fallback exists. The frozen planar TF/projector, map and costmap contracts remain unchanged.
