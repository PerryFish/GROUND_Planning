#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REPORT_DIR="${ROOT}/reports/jetson_nano_deployment"
OUT="${REPORT_DIR}/JETSON_NANO_SYSTEM_INFO_V1.md"
RUN_DIR="${JETSON_NANO_RUN_DIR:-}"
mkdir -p "${REPORT_DIR}" "${RUN_DIR:-${REPORT_DIR}}"

run_cmd() {
  local title="$1"
  shift
  {
    echo
    echo "## ${title}"
    echo
    echo '```text'
    timeout 10s "$@" 2>&1 || true
    echo '```'
  } >>"${OUT}"
}

kernel="$(uname -r 2>/dev/null || echo UNKNOWN)"
ubuntu_version="$(lsb_release -ds 2>/dev/null || echo UNKNOWN)"
l4t_version="$(cat /etc/nv_tegra_release 2>/dev/null | head -1 || echo UNKNOWN)"
cpu_count="$(nproc 2>/dev/null || echo UNKNOWN)"
memory_total="$(free -h 2>/dev/null | awk '/^Mem:/ {print $2}' || echo UNKNOWN)"
disk_free="$(df -h "${ROOT}" 2>/dev/null | awk 'NR==2 {print $4}' || echo UNKNOWN)"
tegrastats_available=NO
command -v tegrastats >/dev/null 2>&1 && tegrastats_available=YES
network_interfaces_detected=NO
ip addr >/dev/null 2>&1 && network_interfaces_detected=YES
jetson_detected=UNKNOWN
[ -r /etc/nv_tegra_release ] && jetson_detected=YES

{
  echo "# Jetson Nano System Info V1"
  echo
  echo "generated_at=$(date -Is)"
  echo
  echo "JETSON_NANO_SYSTEM_INFO_V1"
  echo "jetson_detected=${jetson_detected}"
  echo "ubuntu_version=${ubuntu_version}"
  echo "l4t_version=${l4t_version}"
  echo "kernel=${kernel}"
  echo "cpu_count=${cpu_count}"
  echo "memory_total=${memory_total}"
  echo "disk_free=${disk_free}"
  echo "tegrastats_available=${tegrastats_available}"
  echo "network_interfaces_detected=${network_interfaces_detected}"
  echo "system_info_result=PASS"
  echo
  echo "## Safety"
  echo
  echo "This script is read-only. It does not start Nav2, SLAM, explore_lite, Gazebo, RViz, or publish velocity commands."
} >"${OUT}"

run_cmd "date" date
run_cmd "hostname" hostname
run_cmd "whoami" whoami
run_cmd "pwd" pwd
run_cmd "uname -a" uname -a
run_cmd "lsb_release -a" lsb_release -a
run_cmd "cat /etc/nv_tegra_release" cat /etc/nv_tegra_release
run_cmd "df -h" df -h
run_cmd "free -h" free -h
run_cmd "uptime" uptime
run_cmd "nproc" nproc
run_cmd "lscpu" lscpu
run_cmd "tegrastats timeout 5s" timeout 5s tegrastats
if command -v vcgencmd >/dev/null 2>&1; then
  run_cmd "vcgencmd version" vcgencmd version
else
  {
    echo
    echo "## vcgencmd"
    echo
    echo "NOT_FOUND"
  } >>"${OUT}"
fi
run_cmd "dmesg tail 100" sh -c "dmesg 2>/dev/null | tail -100"
run_cmd "ip addr" ip addr
run_cmd "ip route" ip route
if command -v nmcli >/dev/null 2>&1; then
  run_cmd "nmcli dev status" nmcli dev status
else
  {
    echo
    echo "## nmcli dev status"
    echo
    echo "NOT_FOUND"
  } >>"${OUT}"
fi

[ -n "${RUN_DIR}" ] && cp -a "${OUT}" "${RUN_DIR}/" 2>/dev/null || true
echo "report=${OUT}"

