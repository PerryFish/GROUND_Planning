# P13B And P13C Config Diff

| Property | P13B | P13C before | P13U |
|---|---|---|---|
| Planner namespace | root | `/p13c` | `/p13c` |
| Costmap parameter key | relative tree matched root node | relative tree did not match nested FQN | exact `/p13c/global_costmap/global_costmap` |
| Static map topic | default `map` resolved `/map` | default resolved `/p13c/map` | explicit `/map` |
| Robot frame | `base_link` | intended `base_link`, tree not applied | `base_footprint` |
| Plugins | static, inflation | runtime defaults included obstacle | static, inflation |
| Navfn settings | tolerance 0.5, A*, unknown false | same | unchanged |

P13B generated paths of 117, 122 and 123 poses. The old file was not copied wholesale; only the nested-node contract was made explicit.
