# Probe Versus Smoke Comparison

| Property | Passing probes | Failed smoke | Difference / risk | Fix |
|---|---|---|---|---|
| executable | Nav2 planner_server | same | none | unchanged |
| namespace / node | `/p13c/planner_server` | same | none | unchanged |
| params and map remap | canonical P12 params, `map:=/map` | same | none | unchanged |
| action contract | P13L namespaced compute | same | none | frozen |
| DDS environment | domain 195, FastRTPS UDP, localhost | same runtime.env | none | unchanged |
| node gate | fixed 2 s plus one node list | fixed 2 s plus one node list | vulnerable under RViz and recorder load | shared bounded poll |
| lifecycle | called after node gate | never reached | cascade from node miss | shared state gate |
| action | strict canonical gate | never reached | cascade from node miss | shared action stage |
| extra load | no RViz/recorder in planner probe | RViz and recorder active | discovery scheduling can differ | tolerate bounded discovery |

Planner probe, guard-to-planner probe and smoke now call the same layered readiness function. Full executes the same clean runner; raw sources the shared gate but remains an intentionally deferred stub.
