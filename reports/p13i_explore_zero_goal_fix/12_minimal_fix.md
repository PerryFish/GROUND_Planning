# Minimal fix

The integration fix changes only:

- Humble action-info parsing and raw evidence capture;
- explore's relative-name NavigateToPose remap;
- the observed planner static-layer `/p13c/map` input to canonical `/map`;
- diagnostic observation commands and existing DEBUG log level;
- guard runtime duration versus observation window;
- cleanup-before-summary and functional exit semantics;
- offline frontier/runtime analysis tools and an independent planner probe.

No explore, frontier, map, planner, guard, localization, or TF algorithm source was changed.
