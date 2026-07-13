# Down-Cam Test Node

This directory contains a small ROS test node to help validate the `dual_camera_system` node's stereo processing pipeline.

File: `down_cam_test_node.py`

- Publishes a left/right image pair to `/down_cam/left/image_raw` and `/down_cam/right/image_raw`.
- Publishes a simple odometry message to `/aft_mapped_to_init` (identity pose).
- Subscribes to `/down_cam/disparity_vis` and `/down_cam/camera_cloud` to capture a disparity image and report camera-frame cloud size.

Default behaviour:

- Expects two test images in the current working directory named `test_left.png` and `test_right.png`.
- Will publish 5 frames at `~publish_rate` (default 1 Hz) and then wait up to 10s for responses.
- Saves the first received disparity image to `test_outputs/disparity_received.png` under the workspace.

Usage (from workspace root):

```bash
source devel/setup.bash
# make script executable if needed
chmod +x src/FAST-LIVO2/scripts/down_cam_test_node.py

# run the node
rosrun fast_livo down_cam_test_node.py
```

If your `dual_camera_system` subscribes to different topics, remap them or set params:

```bash
rosrun fast_livo down_cam_test_node.py _left_image:=/path/to/left.png _right_image:=/path/to/right.png _left_topic:=/down_cam/left/image_raw _right_topic:=/down_cam/right/image_raw
```

What to check:

- Open `image_view` to see the disparity topic:
  ```bash
  rosrun image_view image_view image:=/down_cam/disparity_vis
  ```
- Open RViz and add `PointCloud2` display for `/down_cam/camera_cloud` and `/down_cam/point_cloud`. Set Fixed Frame to `camera_init`.
- Check the node log — it prints whether it saved the disparity image and the camera-cloud point count.

If you want, I can (1) include small example images in the repo, or (2) extend the test node to automatically replay a small sequence from a folder — tell me which you prefer.
