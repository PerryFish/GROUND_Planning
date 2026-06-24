# 180s Ground Explore Smoke Test Summary

Started: 2026-06-24T15:33:42+08:00
Workspace: /home/nuaa/ZHY/Ground_Explore_v1


## Command
```bash
pkill old Gazebo/Nav2/RViz/explore processes
```


## Command
```bash
bash scripts/run_tb3_nav2_slam.sh
```

nav_wrapper_pid=28


## Command
```bash
bash scripts/run_m_explore.sh
```

explore_wrapper_pid=248

## Samples

### Sample 01 2026-06-24T15:34:17+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=FAIL action=PASS
- odom_position: x=-1.9999396959018771 y=-0.5000003126134657
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 111
height: 102
origin:
  position:
    x: -2.9336253808131283
    y: -2.5614638304021513
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=10258`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 02 2026-06-24T15:34:38+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-1.9922155369803456 y=-0.7295978584731305
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 111
height: 102
origin:
  position:
    x: -2.9336253808131283
    y: -2.5614638304021513
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=10258`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 03 2026-06-24T15:34:55+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.0356812293189717 y=-0.3908518453514406
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 111
height: 102
origin:
  position:
    x: -2.9336253808131283
    y: -2.5614638304021513
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=10258`
- cmd_vel_nonzero: PASS `nonzero linear_x=-0.05 angular_z=0`
- explore_frontiers_sample: PASS

### Sample 04 2026-06-24T15:35:11+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-1.8606111374153353 y=-0.6145053063576285
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 111
height: 102
origin:
  position:
    x: -2.9336253808131283
    y: -2.5614638304021513
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=10258`
- cmd_vel_nonzero: PASS `nonzero linear_x=-0.05 angular_z=0`
- explore_frontiers_sample: NO_SAMPLE

### Sample 05 2026-06-24T15:35:28+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-1.503504876493555 y=-1.1258808824639133
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 111
height: 102
origin:
  position:
    x: -2.9336253808131283
    y: -2.5674028740029247
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=7755`
- cmd_vel_nonzero: PASS `nonzero linear_x=0.26 angular_z=0`
- explore_frontiers_sample: PASS

### Sample 06 2026-06-24T15:35:44+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=1.3297757346568235 y=-1.6343485534423416
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.950344990568268
    y: -2.57187943959534
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=4018`
- cmd_vel_nonzero: PASS `nonzero linear_x=0.0136842 angular_z=-1`
- explore_frontiers_sample: PASS

### Sample 07 2026-06-24T15:36:04+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=1.6652242871016878 y=0.5717236636093147
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.950344990568268
    y: -2.57187943959534
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=3144`
- cmd_vel_nonzero: PASS `nonzero linear_x=0.246316 angular_z=-0.578947`
- explore_frontiers_sample: NO_SAMPLE

### Sample 08 2026-06-24T15:36:21+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-0.8360528585083882 y=1.6463046892830948
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2967`
- cmd_vel_nonzero: PASS `nonzero linear_x=0.246316 angular_z=-0.0526316`
- explore_frontiers_sample: NO_SAMPLE

### Sample 09 2026-06-24T15:36:39+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.204418228685684 y=-0.28196809458769784
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 10 2026-06-24T15:36:59+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2081522693765963 y=-0.2809965538318925
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 11 2026-06-24T15:37:19+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.211675479816152 y=-0.2798183280599209
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 12 2026-06-24T15:37:39+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.214474310241015 y=-0.27869300382934764
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 13 2026-06-24T15:37:59+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2166862721637175 y=-0.27767730963640014
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 14 2026-06-24T15:38:19+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.218379532018586 y=-0.2768198438025918
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 15 2026-06-24T15:38:39+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.219666599266995 y=-0.2761194761979807
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 16 2026-06-24T15:38:59+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2206122351676036 y=-0.27557675712578766
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 17 2026-06-24T15:39:19+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.221324127036094 y=-0.27515191309502623
- map_info:

```text
A message was lost!!!
	total count change:1
	total count: 1---
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 18 2026-06-24T15:39:39+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.221838828586067 y=-0.27483573411893863
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 19 2026-06-24T15:39:59+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2222309278077645 y=-0.2745896895710794
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 20 2026-06-24T15:40:19+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2224990971372223 y=-0.2744187973201604
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 21 2026-06-24T15:40:38+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2226908012311024 y=-0.2742953194977406
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 22 2026-06-24T15:40:58+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.222822340480303 y=-0.2742099714379788
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 23 2026-06-24T15:41:17+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.222909240215588 y=-0.2741533442661249
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 24 2026-06-24T15:41:37+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.222962925258566 y=-0.2741182801882693
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 25 2026-06-24T15:41:57+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2229887022493937 y=-0.2741015238781863
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 26 2026-06-24T15:42:17+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2229942701517413 y=-0.2740979975714848
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 27 2026-06-24T15:42:36+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2229853872095275 y=-0.2741041743185398
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 28 2026-06-24T15:42:56+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2229652022700583 y=-0.2741175977389251
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 29 2026-06-24T15:43:16+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2229357578591116 y=-0.2741371664407304
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 30 2026-06-24T15:43:35+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2228997276426368 y=-0.2741610738880595
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 31 2026-06-24T15:43:55+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2228589889915065 y=-0.27418802141947
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 32 2026-06-24T15:44:15+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2228130138109448 y=-0.27421848775408747
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 33 2026-06-24T15:44:34+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2227657011983912 y=-0.2742496573678875
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 34 2026-06-24T15:44:55+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2227119504773367 y=-0.27428500797708527
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 35 2026-06-24T15:45:15+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.222659431447868 y=-0.27431952495154555
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE

### Sample 36 2026-06-24T15:45:35+08:00

- topics: map=PASS odom=PASS scan=PASS frontier=PASS action=PASS
- odom_position: x=-2.2226065670717157 y=-0.27435419179568865
- map_info:

```text
map_load_time:
  sec: 0
  nanosec: 0
resolution: 0.05000000074505806
width: 112
height: 103
origin:
  position:
    x: -2.953900120394433
    y: -2.5784082255535257
    z: 0.0
  orientation:
    x: 0.0
    y: 0.0
    z: 0.0
    w: 1.0
---

```
- map_coverage_tokens: `known=0 unknown_tokens=2963`
- cmd_vel_nonzero: not seen in this sample
- explore_frontiers_sample: NO_SAMPLE


## Result Matrix

colcon_build=PASS
nav2_launch=PASS
slam_map_topic=PASS
odom_topic=PASS
scan_topic=PASS
explore_node=PASS
frontier_topic=PASS
navigate_to_pose_action=PASS
cmd_vel_nonzero_seen=PASS
odom_moved_distance_m=0.317
odom_moved_distance_ge_0_3=PASS
map_received=PASS
smoke_test_180s=PASS

Finished: 2026-06-24T15:45:55+08:00
