# V2 Troubleshooting

## RViz Does Not Open

- Confirm `DISPLAY` is set.
- Confirm `rviz2` exists in `PATH`.
- Run `bash scripts/check_v2_rviz_gui_env.sh`.

## RViz Opens But Map Is Missing

- Make sure the fixed frame is `map`.
- Make sure `/map` exists and SLAM has started.
- Restart with the restore wrapper and inspect `test-log/v2_restore_<timestamp>/rviz2.log`.

## FastDDS Domain Errors

- Do not use `ROS_DOMAIN_ID=318`.
- Use `118` or another value `<=232`.

## Gazebo Port Conflicts

- Use a unique `GROUND_EXPLORE_GAZEBO_MASTER_URI`.
- Try `http://127.0.0.1:11520` for restore mode.
- Use `11521`, `11522`, `11523` for benchmark runs.

## Robot Does Not Move

- Check Nav2 nodes are active.
- Check `/navigate_to_pose` exists.
- Verify the wrapper log under `test-log/v2_restore_<timestamp>/`.

## Domain Pollution

- Keep `ROS_LOCALHOST_ONLY=1`.
- Use a clean ROS_DOMAIN_ID per run.
- Stop only via `bash stop_v2_restore_visual_owned.sh`.

## Gazebo GUI Problems

- Keep default headless mode if the GUI is slow.
- Use `GROUND_EXPLORE_GAZEBO_GUI=1` only when you want the client window.
