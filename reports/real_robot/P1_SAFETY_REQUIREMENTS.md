# P1 Safety Requirements

P1 does not enable active control. Before any real robot active control, the following safety chain is required.

| requirement | active_control_status |
|---|---|
| hardware E-stop | REQUIRED |
| software E-stop | REQUIRED |
| cmd_vel mux | REQUIRED |
| deadman switch | REQUIRED |
| speed limits | REQUIRED |
| collision monitor | REQUIRED |
| near-obstacle forced stop | REQUIRED |
| low-speed first motion test | REQUIRED |
| personnel away from test area | REQUIRED |
| locked permission for real `/cmd_vel` publishing | REQUIRED |

## Minimum Active-Control Gate

The P1 safety lock requires all of these before active control can be considered:

```bash
REAL_ROBOT_ACTIVE_CONTROL_CONFIRMED=YES
HARDWARE_ESTOP_VERIFIED=YES
CMD_VEL_MUX_VERIFIED=YES
DEADMAN_SWITCH_VERIFIED=YES
COLLISION_MONITOR_VERIFIED=YES
```

If any value is missing, active control must fail closed.

## Initial Motion Limits

The first active motion test must use conservative limits:

- max linear x: `0.05 m/s`;
- max angular z: `0.2 rad/s`;
- command timeout: `0.5 s`;
- near obstacle stop threshold: `0.30 m`.

## Command Policy

No P1 or P2 script may publish real `/cmd_vel`. Nav2 dry-run output must be remapped to a non-actuating topic until the mux, limiter, deadman, collision monitor, and hardware E-stop are verified.
