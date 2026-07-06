#!/usr/bin/env bash
set -u
set -o pipefail

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
LATEST="${ROOT}/test-log/latest"
RUN_DIR="${GROUND_EXPLORE_RUN_DIR:-${LATEST}}"
if [ -L "${RUN_DIR}" ]; then RUN_DIR="$(readlink -f "${RUN_DIR}")"; fi
mkdir -p "${RUN_DIR}/logs" "${RUN_DIR}/summaries"
rm -f "${LATEST}"
ln -s "${RUN_DIR}" "${LATEST}"
SUMMARY="${RUN_DIR}/tb3_pose_stability_v5_summary.md"

# shellcheck disable=SC1091
source "${ROOT}/scripts/env_ground_explore_host_final.sh" >"${RUN_DIR}/logs/tb3_pose_stability_env.log" 2>&1 || true
export HOME="/home/nuaa"

service_log="${RUN_DIR}/logs/tb3_entity_state_v5.log"
model_log="${RUN_DIR}/logs/model_states_v5.log"
gazebo_entity_state_available=FAIL
model_state_topic_available=FAIL
tb3_model_found=FAIL
tb3_pose_x=UNKNOWN; tb3_pose_y=UNKNOWN; tb3_pose_z=UNKNOWN
tb3_roll=UNKNOWN; tb3_pitch=UNKNOWN; tb3_yaw=UNKNOWN
tb3_linear_velocity=UNKNOWN; tb3_angular_velocity=UNKNOWN

if timeout 8 ros2 service call /get_entity_state gazebo_msgs/srv/GetEntityState "{name: 'turtlebot3_waffle', reference_frame: 'world'}" >"${service_log}" 2>&1 ||
   timeout 8 ros2 service call /gazebo/get_entity_state gazebo_msgs/srv/GetEntityState "{name: 'turtlebot3_waffle', reference_frame: 'world'}" >"${service_log}" 2>&1; then
  if grep -qi "success=True\\|success: true" "${service_log}"; then
    gazebo_entity_state_available=PASS
    tb3_model_found=PASS
  fi
fi

if [ "${tb3_model_found}" != "PASS" ] && timeout 6 ros2 topic echo /model_states --once >"${model_log}" 2>&1; then
  model_state_topic_available=PASS
  grep -q "turtlebot3_waffle" "${model_log}" && tb3_model_found=PASS
fi

if [ "${tb3_model_found}" = "PASS" ] && [ -s "${service_log}" ]; then
  parsed="$(awk '
    /position:/ {pos=1; ori=0; lin=0; ang=0}
    /orientation:/ {ori=1; pos=0; lin=0; ang=0}
    /linear:/ {lin=1; pos=0; ori=0; ang=0}
    /angular:/ {ang=1; pos=0; ori=0; lin=0}
    pos && /^[[:space:]]*x:/ && px=="" {px=$2}
    pos && /^[[:space:]]*y:/ && py=="" {py=$2}
    pos && /^[[:space:]]*z:/ && pz=="" {pz=$2}
    ori && /^[[:space:]]*x:/ && ox=="" {ox=$2}
    ori && /^[[:space:]]*y:/ && oy=="" {oy=$2}
    ori && /^[[:space:]]*z:/ && oz=="" {oz=$2}
    ori && /^[[:space:]]*w:/ && ow=="" {ow=$2}
    lin && /^[[:space:]]*x:/ && lx=="" {lx=$2}
    lin && /^[[:space:]]*y:/ && ly=="" {ly=$2}
    lin && /^[[:space:]]*z:/ && lz=="" {lz=$2}
    ang && /^[[:space:]]*x:/ && ax=="" {ax=$2}
    ang && /^[[:space:]]*y:/ && ay=="" {ay=$2}
    ang && /^[[:space:]]*z:/ && az=="" {az=$2}
    END {
      if (px == "") exit 1;
      sinr=2*(ow*ox+oy*oz); cosr=1-2*(ox*ox+oy*oy); roll=atan2(sinr, cosr);
      sinp=2*(ow*oy-oz*ox); if (sinp > 1) sinp=1; if (sinp < -1) sinp=-1; pitch=atan2(sinp, sqrt(1-sinp*sinp));
      siny=2*(ow*oz+ox*oy); cosy=1-2*(oy*oy+oz*oz); yaw=atan2(siny, cosy);
      lv=sqrt((lx+0)^2+(ly+0)^2+(lz+0)^2); av=sqrt((ax+0)^2+(ay+0)^2+(az+0)^2);
      printf "%s %s %s %.6f %.6f %.6f %.6f %.6f\n", px, py, pz, roll, pitch, yaw, lv, av
    }' "${service_log}" 2>/dev/null || true)"
  if [ -n "${parsed}" ]; then
    read -r tb3_pose_x tb3_pose_y tb3_pose_z tb3_roll tb3_pitch tb3_yaw tb3_linear_velocity tb3_angular_velocity <<<"${parsed}"
  fi
fi

tb3_pose_stable=UNKNOWN
root_cause="Gazebo entity pose was not available."
if [ "${tb3_pose_z}" != "UNKNOWN" ] && [ "${tb3_roll}" != "UNKNOWN" ] && [ "${tb3_pitch}" != "UNKNOWN" ]; then
  if awk -v r="${tb3_roll}" -v p="${tb3_pitch}" -v z="${tb3_pose_z}" -v av="${tb3_angular_velocity}" 'BEGIN {ar=(r<0?-r:r); ap=(p<0?-p:p); exit !((ar < 0.35) && (ap < 0.35) && (z >= 0.0) && (z <= 0.25) && (av < 5.0))}'; then
    tb3_pose_stable=PASS
    root_cause="TurtleBot3 Gazebo pose is upright and within expected z range."
  else
    tb3_pose_stable=FAIL
    root_cause="TurtleBot3 pose is unstable or likely flipping: roll=${tb3_roll}, pitch=${tb3_pitch}, z=${tb3_pose_z}, angular_velocity=${tb3_angular_velocity}."
  fi
fi

cat >"${SUMMARY}" <<EOF
# TB3 Pose Stability V5 Summary

Generated: $(date -Is)
gazebo_entity_state_available=${gazebo_entity_state_available}
model_state_topic_available=${model_state_topic_available}
tb3_model_found=${tb3_model_found}
tb3_pose_x=${tb3_pose_x}
tb3_pose_y=${tb3_pose_y}
tb3_pose_z=${tb3_pose_z}
tb3_roll=${tb3_roll}
tb3_pitch=${tb3_pitch}
tb3_yaw=${tb3_yaw}
tb3_linear_velocity=${tb3_linear_velocity}
tb3_angular_velocity=${tb3_angular_velocity}
tb3_pose_stable=${tb3_pose_stable}
root_cause=${root_cause}
EOF
cat "${SUMMARY}"
