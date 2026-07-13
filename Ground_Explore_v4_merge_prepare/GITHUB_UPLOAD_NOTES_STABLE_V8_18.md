# GitHub Upload Notes Stable V8.18

Repository:

```text
https://github.com/PerryFish/GROUND_Planning.git
```

Primary branch:

```text
stable/v8.18-ctrlc-rviz-shutdown-safe
```

Snapshot branch:

```text
ground-explore-v4-stable-v8.18
```

Tag:

```text
stable-v8.18-ctrlc-rviz-shutdown-safe
```

Commit message:

```text
STABLE V8.18: shutdown-safe RViz keepalive and validated simulation exploration baseline
```

## Manual Upload Package

If GitHub push fails because of network or authentication, upload this package manually:

```text
/home/nuaa/ZHY/Ground_Explore_v4/ground_explore_v4_stable_v8_18_manual_upload.tar.gz
```

## Source Release Package

```text
/home/nuaa/ZHY/Ground_Explore_v4/ground_explore_v4_stable_v8_18_release.tar.gz
```

## Clone Command

```bash
git clone -b stable/v8.18-ctrlc-rviz-shutdown-safe https://github.com/PerryFish/GROUND_Planning.git
```

## Run After Clone

```bash
cd GROUND_Planning && FORCE_HOST_VALIDATION=YES bash scripts/host_run_v8_18_forced_host_sim_validation_shutdown_safe.sh
```

If RViz or Gazebo cannot start, use a normal Ubuntu graphical terminal. A restricted Codex/sandbox environment usually cannot provide the required display/runtime access.

