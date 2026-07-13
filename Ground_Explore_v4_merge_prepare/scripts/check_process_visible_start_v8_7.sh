#!/usr/bin/env bash
set -u
set -o pipefail

name=UNKNOWN
pattern=""
timeout_sec=20
output_md=""
expected_visible_window=NO
while [ "$#" -gt 0 ]; do
  case "$1" in
    --name) name="$2"; shift 2 ;;
    --pattern) pattern="$2"; shift 2 ;;
    --timeout-sec) timeout_sec="$2"; shift 2 ;;
    --output-md) output_md="$2"; shift 2 ;;
    --expected-visible-window) expected_visible_window="$2"; shift 2 ;;
    *) shift ;;
  esac
done

[ -n "${output_md}" ] || output_md="/tmp/check_process_visible_start_v8_7_${name}.md"
mkdir -p "$(dirname "${output_md}")"
start="$(date +%s)"
pid_list=""
status=FAIL
while true; do
  pid_list="$(pgrep -af "${pattern}" 2>/dev/null | grep -v 'check_process_visible_start_v8_7.sh' || true)"
  if [ -n "${pid_list}" ]; then
    status=PASS
    break
  fi
  now="$(date +%s)"
  [ $((now - start)) -ge "${timeout_sec}" ] && break
  sleep 1
done
elapsed=$(( $(date +%s) - start ))
cat >"${output_md}" <<EOF
process_name=${name}
pattern=${pattern}
expected_visible_window=${expected_visible_window}
pid_found=$([ "${status}" = PASS ] && echo YES || echo NO)
pid_list=$(printf '%s' "${pid_list}" | tr '\n' ';')
elapsed_sec=${elapsed}
status=${status}
EOF
cat "${output_md}"
[ "${status}" = PASS ] && exit 0 || exit 10
