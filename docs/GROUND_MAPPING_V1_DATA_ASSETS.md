# External data assets

The following runtime data are intentionally excluded from Git.

Raw rosbag:

rosbag2_2026_06_26-11_03_11

Derived FAST-LIVO rosbag:

derived_rosbags/rosbag2_v6_fast_livo_p10_v6_p10_20260710_212013

FAST-LIVO ORB vocabulary:

fast_livo_reprocess_ws/src/fast_livo/ORBvoc.txt

ORBvoc recorded size:

145250924 bytes

ORBvoc recorded SHA256:

f8dd027f7a6cb88129821341194d7f2c75b77b3394257ddd0d2229863d1a3570

Restore ORBvoc.txt locally to the exact relative path before running
workflows that require this external visual vocabulary.

Generated build, install, log, colcon_build, colcon_log, PCD, rosbag
and compressed archive artifacts are also excluded.
