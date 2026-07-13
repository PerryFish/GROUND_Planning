# Bag Completion Handling

Natural bag exit is read from the owned process exit code and recorded as `BAG_PLAYBACK_COMPLETED`. The runner waits `POST_BAG_GRACE_SEC` and does not classify frozen `/clock` after bag exit as a clock stall. A live bag failure, early exit or total timeout receives a distinct class.
