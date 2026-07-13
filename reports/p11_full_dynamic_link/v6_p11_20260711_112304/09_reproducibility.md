# Reproducibility

Result: `PASS_WITH_WARNINGS_0P5_REQUIRED_FOR_LOCAL_REGISTERED_COVERAGE`.

P11 ran adapter replay at 1.0x and 0.5x.

1.0x showed full odom coverage but local registered coverage 0.9300801165331392, below the 0.95 threshold.
0.5x showed local registered coverage 0.9997572226268512 and is the selected complete replay evidence.

This means the full dynamic mapping/adapter chain is reproducible only with an offline throughput warning.
