# Explore Goal Guard

Result: `BLOCKED_BY_INVALID_CANONICAL_MAP`.

P11 created an offline guard evaluation against the P11 canonical map because the online safe planner was blocked.

Raw explore goals evaluated: 20.
- raw occupied goals: 6
- raw unknown goals: 10

Guard result:
- forwarded safe free goals: 10
- relocated goals: 7
- rejected goals: 10
- forwarded occupied: 0
- forwarded unknown: 0
- forwarded out of bounds: 0

This proves the guard can detect and reject/relocate unsafe raw goals, but it is not an online guarded explore pass because the planner/map stage is blocked.
