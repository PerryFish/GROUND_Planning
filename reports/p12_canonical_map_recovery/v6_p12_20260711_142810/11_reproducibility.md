# Reproducibility

The full offline ray-tracing validation is deterministic over the FAST-LIVO derived bag. The corrected header-time map count is independent of replay rate:

- rate 0.5 expected map count: 412
- rate 1.0 expected map count: 412
- difference ratio: 0.0

Online reproduction could not be completed because DDS socket creation is blocked by the execution sandbox. Logs are stored under `logs/smoke_1p0_*` and `logs/rate_1p0_*`.
