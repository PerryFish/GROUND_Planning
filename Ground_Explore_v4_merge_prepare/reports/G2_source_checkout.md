# G2 Source Checkout

Generated: 2026-06-29T15:20:30+08:00

## Commands Executed

```bash
mkdir -p /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src
cd /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src
git clone https://github.com/robo-friends/m-explore-ros2.git /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src/m-explore-ros2
cd /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src/m-explore-ros2 && git status --short || true
cd /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src/m-explore-ros2 && git remote -v || true
cd /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src/m-explore-ros2 && git rev-parse HEAD || true
find /home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src/m-explore-ros2 -maxdepth 5 -type f | grep -E "explore.launch.py|params.yaml|package.xml|CMakeLists.txt" | sort
```

## Result

```text
m_explore_clone=FAIL
failure=git clone could not connect to github.com
remote=https://github.com/robo-friends/m-explore-ros2.git
m_explore_commit=NONE
```

Observed clone error:

```text
fatal: unable to access 'https://github.com/robo-friends/m-explore-ros2.git/': Couldn't connect to server
```

## Package and File Inventory

No `m-explore-ros2` package files were present in `/home/nuaa/ZHY/Ground_Explore_v4/ros2_ws/src` after the failed clone.

## Decision

G2 is blocked by network access to GitHub. Continue to G3/G4 diagnostics and generate repeatable scripts, but `explore_lite` cannot build until the source checkout is present.
