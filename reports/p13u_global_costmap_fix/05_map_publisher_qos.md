# Map Publisher QoS

P12 projector source publishes `/map` as `nav_msgs/OccupancyGrid` with RELIABLE reliability, TRANSIENT_LOCAL durability, KEEP_LAST history and depth 1. The runtime probe saves verbose endpoint evidence.

StaticLayer therefore retains transient-local subscription. Downgrading to volatile is neither required nor supported by current evidence.
