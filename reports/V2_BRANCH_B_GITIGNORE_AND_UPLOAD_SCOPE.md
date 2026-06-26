# V2 Branch B Gitignore and Upload Scope

- Date: 2026-06-26
- Workspace: /home/nuaa/ZHY/Ground_Explore_v2

## Gitignore Scope

- `build/`, `install/`, `log/`, `logs/`
- `runtime/`
- `test-log/` transient outputs
- `*.bag`, `*.db3`, `*.mcap`
- `__pycache__/`, `.pytest_cache/`, `.cache/`
- temporary RViz/autosave files

## Source Scope to Keep

- `scripts/`
- `rviz/`
- `worlds/`
- `docs/`
- top-level wrapper scripts
- key reports only

## Notes

The `.gitignore` was extended to avoid uploading large simulator outputs and runtime logs.
