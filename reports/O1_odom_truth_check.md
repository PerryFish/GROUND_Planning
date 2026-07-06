# O1 Odom Truth Check

Generated: 2026-06-30T10:54:30+08:00

## ROS CLI Sampling Result

Codex sandbox ROS CLI calls returned repeated socket/transport errors:

```text
PermissionError: [Errno 1] Operation not permitted
TRANSPORT_UDP Error creating socket: Operation not permitted
All whitelist interfaces were filtered out
```

Therefore `ros2 topic list`, `ros2 topic info`, `ros2 topic echo`, `ros2 topic hz`, and `tf2_echo` are not reliable in this sandbox for live truth checks.

## Non-CLI Evidence

The latest successful host run log proves the Gazebo diff drive plugin advertised odometry and odom TF:

```text
turtlebot3_diff_drive: Advertise odometry on [/odom]
turtlebot3_diff_drive: Publishing odom transforms between [odom] and [base_footprint]
```

The user-provided startup summary also had:

```text
odom_published=PASS
odom_tf_published=PASS
tf_topic=PASS
```

## Result Fields

odom_topic_listed=UNKNOWN_IN_CODEX_SANDBOX
odom_has_publisher=UNKNOWN_IN_CODEX_SANDBOX
odom_echo_once=FAIL
odom_streaming=FAIL
odom_tf_valid=PASS_FROM_LOG
odom_echo_qos_or_timeout_issue=YES
odom_topic_false_negative=YES
root_cause=/odom is advertised by Gazebo diff drive and odom TF is published, but the old startup script relied on ros2 topic echo sampling that can fail under QoS/timeout or Codex sandbox transport restrictions.

## Decision

Do not classify core as failed only because `/odom --once` times out when log evidence and odom TF publication are present.
