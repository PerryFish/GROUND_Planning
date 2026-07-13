#!/usr/bin/env python3
import argparse
import glob
import os
from datetime import datetime


ROOT_DEFAULT = "/home/nuaa/ZHY/Ground_Explore_v4"


def read_text(path, limit=2_000_000):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read(limit)
    except OSError:
        return ""


def read_kv(path):
    data = {}
    text = read_text(path)
    for raw in text.splitlines():
        line = raw.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        data[k.strip()] = v.strip()
    return data


def locate_stable_run_dir(log_dir):
    p = os.path.join(log_dir, "stable_run_dir.txt")
    if os.path.exists(p):
        value = read_text(p).strip()
        if value and value != "UNKNOWN" and os.path.isdir(value):
            return value
    return ""


def gather_paths(root, log_dir, include_previous=False):
    paths = []
    stable_dir = locate_stable_run_dir(log_dir)
    roots = [log_dir]
    if stable_dir:
        roots.append(stable_dir)
    if include_previous:
        roots.extend(sorted(glob.glob(os.path.join(root, "test-log", "v8_15_sim_validation_*")))[-3:])
        roots.extend(sorted(glob.glob(os.path.join(root, "test-log", "*persistent_interactive_rviz_return_home_v8_14*")))[-3:])
    for base in roots:
        if not base or not os.path.isdir(base):
            continue
        for pattern in [
            "**/*gzserver*.log", "**/*gzclient*.log", "**/*gazebo*",
            "**/*stable_entrypoint_console.log", "**/*console*.log",
            "**/*robust_gate*.md", "**/*FINAL_SUMMARY.md",
            "**/V8_16_EXECUTION_ENVIRONMENT_DIAGNOSIS.md",
            "**/v8_16_environment_raw.log",
            "**/V8_15_SIM_VALIDATION_SUMMARY.md",
        ]:
            paths.extend(glob.glob(os.path.join(base, pattern), recursive=True))
    if include_previous:
        paths.extend(glob.glob(os.path.join(root, "reports", "V8_15_SIM_VALIDATION_SUMMARY.md")))
    return sorted(set(p for p in paths if os.path.isfile(p)))


def yes(flag):
    return "YES" if flag else "NO"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--root", default=ROOT_DEFAULT)
    ap.add_argument("--log-dir", required=True)
    args = ap.parse_args()
    root = os.path.realpath(args.root)
    log_dir = os.path.realpath(args.log_dir)
    os.makedirs(os.path.join(root, "reports"), exist_ok=True)
    os.makedirs(log_dir, exist_ok=True)

    paths = gather_paths(root, log_dir, include_previous=False)
    previous_paths = gather_paths(root, log_dir, include_previous=True)
    corpus = "\n".join(read_text(p) for p in paths)
    previous_corpus = "\n".join(read_text(p) for p in previous_paths)
    lower = corpus.lower()
    previous_lower = previous_corpus.lower()

    gzserver_op = (
        "getifaddres: operation not permitted" in lower
        or "getifaddrs: operation not permitted" in lower
        or ("getifaddrs" in lower and "operation not permitted" in lower)
    )
    gzclient_op = gzserver_op and ("gzclient" in lower or "terminate called" in lower)
    unable_addr = "unable to get local interface addresses" in lower
    core_dumped = "core" in lower and ("dump" in lower or "已中止" in corpus or "aborted" in lower)
    spawn_missing = (
        "spawn_service_snapshot=fail" in lower
        or "spawn_service=fail" in lower
        or "/spawn_entity" in lower and ("missing" in lower or "unavailable" in lower)
    )
    display_glx = any(s in lower for s in ["glx", "opengl", "could not connect to display", "qt.qpa.xcb", "no protocol specified"])
    false_gate = "gazebo_gate_false_fail_prevented=yes" in lower
    gazebo_failure = any([gzserver_op, gzclient_op, unable_addr, core_dumped, spawn_missing, display_glx, "gazebo_start_result=fail" in lower])

    failure_class = "NONE"
    algorithm_failure = "NO"
    recommended_action = "NONE"
    if gzserver_op or gzclient_op or unable_addr:
        failure_class = "RESTRICTED_EXECUTION_ENVIRONMENT"
        algorithm_failure = "NO"
        recommended_action = "RUN_IN_NORMAL_UBUNTU_TERMINAL"
    elif display_glx:
        failure_class = "DISPLAY_GLX_FAIL"
        algorithm_failure = "NO"
        recommended_action = "FIX_GAZEBO_ENV"
    elif spawn_missing:
        failure_class = "SPAWN_SERVICE_MISSING"
        algorithm_failure = "NO"
        recommended_action = "FIX_GAZEBO_ENV"
    elif gazebo_failure:
        failure_class = "GAZEBO_START_FAIL"
        algorithm_failure = "NO"
        recommended_action = "FIX_GAZEBO_ENV"
    else:
        stable_dir = locate_stable_run_dir(log_dir)
        summary_paths = glob.glob(os.path.join(stable_dir, "*FINAL_SUMMARY.md")) if stable_dir else []
        summary = read_kv(summary_paths[-1]) if summary_paths else {}
        final_status = summary.get("final_status", "UNKNOWN")
        if final_status in {"FAIL", "PARTIAL"}:
            failure_class = "ALGORITHM_STAGE_FAIL"
            algorithm_failure = "YES"
            recommended_action = "FIX_ALGORITHM_STAGE"

    out = {
        "gazebo_failure_detected": yes(gazebo_failure),
        "gzserver_operation_not_permitted": yes(gzserver_op),
        "gzclient_operation_not_permitted": yes(gzclient_op),
        "unable_get_local_interface_addresses": yes(unable_addr),
        "gzclient_core_dumped": yes(core_dumped),
        "gzserver_exited_early": yes("gzserver_alive=no" in lower or "gzserver exited" in lower),
        "spawn_service_missing": yes(spawn_missing),
        "display_or_glx_issue": yes(display_glx),
        "gazebo_false_gate": yes(false_gate),
        "failure_class": failure_class,
        "algorithm_failure": algorithm_failure,
        "recommended_action": recommended_action,
        "v8_15_failure_reclassified": "RESTRICTED_EXECUTION_ENVIRONMENT" if (
            "operation not permitted" in previous_lower
            and "unable to get local interface addresses" in previous_lower
        ) else "UNKNOWN",
        "classified_log_count": str(len(paths)),
    }

    report = os.path.join(root, "reports", "V8_16_GAZEBO_FAILURE_CLASSIFICATION.md")
    local = os.path.join(log_dir, "V8_16_GAZEBO_FAILURE_CLASSIFICATION.md")
    generated = datetime.now().astimezone().isoformat(timespec="seconds")
    with open(report, "w", encoding="utf-8") as f:
        f.write("# V8.16 Gazebo Failure Classification\n\n")
        f.write(f"generated_at={generated}\n")
        f.write(f"log_dir={log_dir}\n\n")
        f.write("GROUND_EXPLORE_V4_V8_16_GAZEBO_FAILURE_CLASSIFICATION\n")
        for k, v in out.items():
            f.write(f"{k}={v}\n")
    try:
        with open(local, "w", encoding="utf-8") as f:
            f.write(read_text(report))
    except OSError:
        pass
    print(f"failure_class={failure_class}")


if __name__ == "__main__":
    main()
