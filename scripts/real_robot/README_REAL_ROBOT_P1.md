# Real Robot P1 Scripts

These scripts are for interface audit and topic mapping only.

They do not start Gazebo, RViz, Nav2, SLAM, or explore_lite. They do not publish
`/cmd_vel`.

## Scripts

- `audit_real_robot_topics_p1.sh`: read-only ROS graph/topic/type/hz snapshot.
- `audit_real_robot_tf_p1.py`: read-only TF availability snapshot.
- `check_real_robot_safety_lock_p1.sh`: fail-closed active-control gate.
- `generate_real_robot_profile_from_template_p1.py`: generates a dry-run profile from templates.

## Expected P2 Use

Bring up real sensors and base-state publishing with motor output disabled, then
run the topic and TF audit scripts. Active control remains locked until all
safety confirmations are verified.
