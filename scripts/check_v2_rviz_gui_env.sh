#!/usr/bin/env bash
set -euo pipefail

display_status="EMPTY"
rviz_status="NOT_IN_PATH"
x_status="NOT_TRIED"
rviz_path=""

if [ -n "${DISPLAY:-}" ]; then
  display_status="SET"
fi

if command -v rviz2 >/dev/null 2>&1; then
  rviz_status="IN_PATH"
  rviz_path="$(command -v rviz2)"
fi

if command -v xset >/dev/null 2>&1; then
  if xset q >/dev/null 2>&1; then
    x_status="XSET_PASS"
  else
    x_status="XSET_FAIL"
  fi
elif command -v xdpyinfo >/dev/null 2>&1; then
  if xdpyinfo >/dev/null 2>&1; then
    x_status="XDPYINFO_PASS"
  else
    x_status="XDPYINFO_FAIL"
  fi
else
  x_status="NO_X_CHECK_TOOL"
fi

printf 'DISPLAY=%s\n' "${DISPLAY:-}"
printf 'rviz2_path=%s\n' "${rviz_path:-}"
printf 'x_server_check=%s\n' "${x_status}"

if [ -z "${DISPLAY:-}" ]; then
  printf 'rviz_gui_env=FAIL_NO_DISPLAY\n'
else
  printf 'rviz_gui_env=PASS_OR_UNVERIFIED\n'
fi
