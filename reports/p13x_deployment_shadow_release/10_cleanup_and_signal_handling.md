# Cleanup And Signals

Owned process cleanup remains bounded and identity checked. SIGINT is handled by the existing process manager and full runner trap; final acceptance requires zero owned processes and zero remaining P13C nodes. Forced cleanup cannot become a functional PASS.
