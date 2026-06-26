# V2U-2 RViz GUI Environment Check

- Date: 2026-06-26
- Workspace: /home/nuaa/ZHY/Ground_Explore_v2

## Checks

- `DISPLAY` presence: checked at runtime.
- `rviz2` in PATH: checked at runtime.
- `xset q` / `xdpyinfo`: attempted only when present; missing tools do not fail the check.
- No false failure is inferred from Codex sandbox GUI limitations.

## Output Contract

- `DISPLAY` empty => `rviz_gui_env=FAIL_NO_DISPLAY`
- `DISPLAY` set => `rviz_gui_env=PASS_OR_UNVERIFIED`
