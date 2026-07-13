# TF Closure Validation

status: BLOCKED

Bag has no `/tf` or `/tf_static`. V6 bridge can publish map/odom/base transforms only after native `/aft_mapped_to_init` odometry arrives. Since that topic is absent and no FAST-LIVO reprocess was available, Nav2 global frame to robot base frame was not closed.

No validation-only static TF was added because there was no V6 calibration evidence proving the missing transforms.
