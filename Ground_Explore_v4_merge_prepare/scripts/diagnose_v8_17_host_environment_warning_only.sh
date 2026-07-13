#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LOG_DIR="${ROOT}/test-log/latest"

while [ "$#" -gt 0 ]; do
  case "$1" in
    --root) ROOT="$2"; shift 2 ;;
    --log-dir) LOG_DIR="$2"; shift 2 ;;
    *) shift ;;
  esac
done

if [ -L "${LOG_DIR}" ]; then LOG_DIR="$(readlink -f "${LOG_DIR}")"; fi
mkdir -p "${LOG_DIR}/logs" "${ROOT}/reports"
REPORT="${ROOT}/reports/V8_17_HOST_ENVIRONMENT_WARNING_ONLY.md"
LOCAL_REPORT="${LOG_DIR}/V8_17_HOST_ENVIRONMENT_WARNING_ONLY.md"
RAW="${LOG_DIR}/logs/v8_17_host_environment_warning_raw.log"

display_available="NO"
[ -n "${DISPLAY:-}" ] && display_available="YES"
gzserver_available="NO"
gzclient_available="NO"
rviz2_available="NO"
command -v gzserver >/dev/null 2>&1 && gzserver_available="YES"
command -v gzclient >/dev/null 2>&1 && gzclient_available="YES"
command -v rviz2 >/dev/null 2>&1 && rviz2_available="YES"

{
  echo "date=$(date -Is)"
  echo "hostname=$(hostname 2>/dev/null || echo UNKNOWN)"
  echo "whoami=$(whoami 2>/dev/null || echo UNKNOWN)"
  echo "pwd=$(pwd)"
  echo "DISPLAY=${DISPLAY:-}"
  echo "XDG_SESSION_TYPE=${XDG_SESSION_TYPE:-}"
  echo "ROS_DISTRO=${ROS_DISTRO:-}"
  echo "ROS_DOMAIN_ID=${ROS_DOMAIN_ID:-}"
  echo "RMW_IMPLEMENTATION=${RMW_IMPLEMENTATION:-}"
  echo "ROS_LOCALHOST_ONLY=${ROS_LOCALHOST_ONLY:-}"
  echo "FORCE_HOST_VALIDATION=${FORCE_HOST_VALIDATION:-NO}"
  echo
  echo "[env filtered]"
  env | sort | grep -E '^(ROS|RMW|DDS|FASTRTPS|FASTDDS|GAZEBO|GZ|DISPLAY|XDG_SESSION_TYPE|CODEX|SANDBOX|container)=' || true
  echo
  echo "[which]"
  command -v gzserver || true
  command -v gzclient || true
  command -v rviz2 || true
  echo
  echo "[ip addr]"
  timeout 6 ip addr 2>&1 || true
  echo
  echo "[hostname -I]"
  timeout 6 hostname -I 2>&1 || true
  echo
  echo "[python getifaddrs probe]"
  timeout 8 python3 - <<'PY'
import ctypes
import sys

class IfAddrs(ctypes.Structure):
    pass

IfAddrs._fields_ = [
    ("ifa_next", ctypes.POINTER(IfAddrs)),
    ("ifa_name", ctypes.c_char_p),
    ("ifa_flags", ctypes.c_uint),
    ("ifa_addr", ctypes.c_void_p),
    ("ifa_netmask", ctypes.c_void_p),
    ("ifa_ifu", ctypes.c_void_p),
    ("ifa_data", ctypes.c_void_p),
]

libc = ctypes.CDLL(None, use_errno=True)
ptr = ctypes.POINTER(IfAddrs)()
rc = libc.getifaddrs(ctypes.byref(ptr))
if rc != 0:
    err = ctypes.get_errno()
    print(f"getifaddrs_rc={rc}")
    print(f"getifaddrs_errno={err}")
    print(f"getifaddrs_error={OSError(err).strerror}")
    sys.exit(10)
try:
    names = []
    cur = ptr
    while cur:
        if cur.contents.ifa_name:
            names.append(cur.contents.ifa_name.decode(errors="replace"))
        cur = cur.contents.ifa_next
    print("getifaddrs_rc=0")
    print("if_names=" + ",".join(sorted(set(names))))
finally:
    libc.freeifaddrs(ptr)
PY
} >"${RAW}" 2>&1

network_interface_query="PASS"
operation_not_permitted_risk="NO"
if grep -qiE 'Operation not permitted|Permission denied|getifaddrs_rc=[^0]' "${RAW}"; then
  network_interface_query="FAIL"
fi
if grep -qiE 'Operation not permitted|getifaddrs_error=.*not permitted|Unable to get local interface addresses' "${RAW}"; then
  operation_not_permitted_risk="YES"
fi

codex_or_sandbox_hint="NO"
if env | grep -qiE 'CODEX|SANDBOX|container='; then
  codex_or_sandbox_hint="YES"
fi

environment_blocks_run="NO"
recommended_action="CONTINUE_FORCED_HOST_VALIDATION_OR_RUN_IN_NORMAL_TERMINAL"
cat >"${REPORT}" <<EOF
# V8.17 Host Environment Warning Only

generated_at=$(date -Is)
raw_log=${RAW}

GROUND_EXPLORE_V4_V8_17_HOST_ENVIRONMENT_WARNING_ONLY
root=${ROOT}
display_available=${display_available}
gzserver_available=${gzserver_available}
gzclient_available=${gzclient_available}
rviz2_available=${rviz2_available}
ros_distro=${ROS_DISTRO:-UNKNOWN}
ros_domain_id=${ROS_DOMAIN_ID:-UNKNOWN}
rmw_implementation=${RMW_IMPLEMENTATION:-UNKNOWN}
ros_localhost_only=${ROS_LOCALHOST_ONLY:-UNKNOWN}
network_interface_query=${network_interface_query}
operation_not_permitted_risk=${operation_not_permitted_risk}
codex_or_sandbox_hint=${codex_or_sandbox_hint}
force_host_validation=${FORCE_HOST_VALIDATION:-NO}
environment_warning_only=YES
environment_blocks_run=${environment_blocks_run}
recommended_action=${recommended_action}
EOF

cp -a "${REPORT}" "${LOCAL_REPORT}" 2>/dev/null || true
cat "${REPORT}"

if [ "${V8_17_ABORT_ON_ENV_RISK:-NO}" = "YES" ] && { [ "${operation_not_permitted_risk}" = "YES" ] || [ "${display_available}" != "YES" ]; }; then
  exit 20
fi
exit 0

