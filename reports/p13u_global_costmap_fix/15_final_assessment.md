# Final Assessment

`overall_result=PASS_GLOBAL_COSTMAP_FIX_HOST_PROBES_REQUIRED`

Static evidence identifies namespace resolution and unmatched nested parameter keys as the map failure. The repair makes the StaticLayer `/map` and QoS contract explicit and blocks smoke before exploration when costmap readiness is absent. Both online probes remain required on the ordinary Ubuntu host.
