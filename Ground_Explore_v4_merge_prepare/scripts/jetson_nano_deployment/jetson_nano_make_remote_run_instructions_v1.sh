#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${ROOT}/reports/jetson_nano_deployment/JETSON_NANO_REMOTE_RUN_INSTRUCTIONS_V1.md"
mkdir -p "${ROOT}/reports/jetson_nano_deployment"

cat >"${OUT}" <<'EOF'
# Jetson Nano Remote Run Instructions V1

GROUND_EXPLORE_V4_JETSON_NANO_REMOTE_RUN_INSTRUCTIONS_V1

active_control_enabled=NO
publishes_cmd_vel=NO
starts_nav2=NO
starts_slam=NO
starts_explore=NO
starts_gazebo=NO
starts_rviz=NO

## Method A: Repository Already Cloned On Jetson Nano

```bash
cd ~/GROUND_Planning
bash scripts/jetson_nano_deployment/jetson_nano_quick_deploy_readonly_v1.sh
```

## Method B: Clone Stable Branch First

```bash
git clone -b stable/v8.18-ctrlc-rviz-shutdown-safe https://github.com/PerryFish/GROUND_Planning.git
cd GROUND_Planning
bash scripts/jetson_nano_deployment/jetson_nano_quick_deploy_readonly_v1.sh
```

If the stable branch is not available, use the fallback:

```bash
git clone https://github.com/PerryFish/GROUND_Planning.git
cd GROUND_Planning
git branch -a
git checkout ground-explore-v4-stable-v8.18
```

## Method C: SSH Template From Host PC

Set:

```bash
export JETSON_USER=CHANGE_ME
export JETSON_HOST=CHANGE_ME
export JETSON_PATH=~/GROUND_Planning
```

Run:

```bash
ssh $JETSON_USER@$JETSON_HOST 'cd ~/GROUND_Planning && bash scripts/jetson_nano_deployment/jetson_nano_quick_deploy_readonly_v1.sh'
```

Fetch package:

```bash
scp $JETSON_USER@$JETSON_HOST:~/GROUND_Planning/latest_jetson_nano_quick_deploy_readonly_v1_package.tar.gz .
```

Send this package to GPT for analysis:

```text
~/GROUND_Planning/latest_jetson_nano_quick_deploy_readonly_v1_package.tar.gz
```
EOF

echo "report=${OUT}"

