# Explore Action Contract

Source inspection confirms `explore_lite` uses `nav2_msgs/action/NavigateToPose` and `ACTION_NAME` is `navigate_to_pose` for ROS 2 Humble builds. With no namespace this resolves to `/navigate_to_pose`.

The `Costmap2DClient` default parameter is `costmap_topic=costmap`; previous P13 launched explore_lite without overriding this, so it waited forever for `costmap` while P13 publishes `/map`.

P13B fix: launch explore_lite with `-p costmap_topic:=/map` and start it only after the guard action server is ready.
