# Costmap Checker Consistency

Previous checker used original `/map` and repeated configuration-space inflation after Nav2 had already planned successfully, causing three false PATH_COLLISION_OR_UNKNOWN rejections.

P13C guard now separates responsibilities:

- `/map`: classify raw frontier and search relocation candidate inside known free space.
- Nav2 global costmap: check returned Nav2 path.

Default checker costmap topic is `/p13c/global_costmap/costmap`. If no synchronized global costmap snapshot is available, checker returns `CHECKER_INSUFFICIENT_EVIDENCE` instead of false collision. It does not repeat inflation on already-inflated costmap; it checks lethal, unknown, out-of-bounds separately and interpolates path poses at <= resolution/2.
