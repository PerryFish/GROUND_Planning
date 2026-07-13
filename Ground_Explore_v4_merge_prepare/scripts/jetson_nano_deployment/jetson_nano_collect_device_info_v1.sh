#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
REPORT_DIR="${ROOT}/reports/jetson_nano_deployment"
OUT="${REPORT_DIR}/JETSON_NANO_DEVICE_INFO_V1.md"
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

usb_devices_detected=NO
serial_devices_detected=NO
video_devices_detected=NO
can_devices_detected=NO
lsusb >/tmp/jetson_usb_v1.txt 2>/dev/null && [ -s /tmp/jetson_usb_v1.txt ] && usb_devices_detected=YES
ls /dev/ttyUSB* /dev/ttyACM* >/tmp/jetson_serial_v1.txt 2>/dev/null && [ -s /tmp/jetson_serial_v1.txt ] && serial_devices_detected=YES
ls /dev/video* >/tmp/jetson_video_v1.txt 2>/dev/null && [ -s /tmp/jetson_video_v1.txt ] && video_devices_detected=YES
ls /dev/can* >/tmp/jetson_can_v1.txt 2>/dev/null && [ -s /tmp/jetson_can_v1.txt ] && can_devices_detected=YES
possible_lidar_device="$(cat /tmp/jetson_serial_v1.txt 2>/dev/null | head -1 || echo CHANGE_ME)"
possible_stereo_camera_device="$(cat /tmp/jetson_video_v1.txt 2>/dev/null | head -1 || echo CHANGE_ME)"
possible_base_driver_device="$(cat /tmp/jetson_serial_v1.txt 2>/dev/null | tail -1 || echo CHANGE_ME)"
result=PASS
[ "${usb_devices_detected}" = "NO" ] && result=PARTIAL

{
  echo "# Jetson Nano Device Info V1"
  echo
  echo "generated_at=$(date -Is)"
  echo
  echo "JETSON_NANO_DEVICE_INFO_V1"
  echo "usb_devices_detected=${usb_devices_detected}"
  echo "serial_devices_detected=${serial_devices_detected}"
  echo "video_devices_detected=${video_devices_detected}"
  echo "can_devices_detected=${can_devices_detected}"
  echo "possible_lidar_device=${possible_lidar_device}"
  echo "possible_stereo_camera_device=${possible_stereo_camera_device}"
  echo "possible_base_driver_device=${possible_base_driver_device}"
  echo "device_info_result=${result}"
  echo
  echo "## Safety"
  echo
  echo "This script is read-only and does not command motion."
} >"${OUT}"

run_cmd "lsusb" lsusb
run_cmd "lsusb -t" lsusb -t
run_cmd "device nodes" sh -c "ls /dev/ttyUSB* /dev/ttyACM* /dev/video* /dev/i2c* /dev/spidev* /dev/can* 2>/dev/null || true"
if command -v v4l2-ctl >/dev/null 2>&1; then
  run_cmd "v4l2-ctl --list-devices" v4l2-ctl --list-devices
else
  {
    echo
    echo "## v4l2-ctl --list-devices"
    echo
    echo "NOT_FOUND"
  } >>"${OUT}"
fi
run_cmd "dmesg device hints" sh -c "dmesg 2>/dev/null | grep -iE 'usb|tty|video|camera|lidar|rplidar|laser|stereo|imu|can' | tail -200"

[ -n "${RUN_DIR}" ] && cp -a "${OUT}" "${RUN_DIR}/" 2>/dev/null || true
echo "report=${OUT}"

