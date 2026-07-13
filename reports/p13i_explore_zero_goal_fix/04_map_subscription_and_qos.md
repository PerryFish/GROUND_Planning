# Map subscription and QoS

The latest log proves the full `/map` callback unblocked the Costmap2DClient constructor. Current publisher/subscriber counts were not captured and remain unknown.

The next diagnostic run saves verbose `/map` and `/map_updates` topic info, explore node info, topic types, and a derived observability JSON containing publisher/subscriber counts and map-subscription detection. No map QoS or projector code was changed.

