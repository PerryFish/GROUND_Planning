# Initialization And Finalization

The online order is: action client initialized, goal accepted, SIGINT received, then action client finalized. Finalization occurred during process-manager cleanup after the single-shot gate failed; it was not spontaneous member destruction.
