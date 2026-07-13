# Explore Navigate Relative Remap Fix

The installed explore source defines `ACTION_NAME` as the relative name `navigate_to_pose` and creates its action client from that constant. Its launch remap is therefore:

```text
-r navigate_to_pose:=/navigate_to_pose
```

The old `/p13c/navigate_to_pose` source form is rejected by static tests. The guard continues to serve the absolute `/navigate_to_pose`; no frontier or guard algorithm was modified.
