#!/usr/bin/env python3
import argparse
import json
from pathlib import Path


def first_line(lines, needle):
    for index, line in enumerate(lines, 1):
        if needle in line:
            return index
    return 0


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--log", required=True)
    parser.add_argument("--output-json", required=True)
    args = parser.parse_args()
    lines = Path(args.log).read_text(encoding="utf-8", errors="replace").splitlines()
    initialized = first_line(lines, "Action client initialized")
    created = first_line(lines, "EXPLORE_ACTION_CLIENT_CREATED")
    finalized = first_line(lines, "Action client finalized")
    destructor = first_line(lines, "EXPLORE_ACTION_CLIENT_NODE_DESTRUCTOR")
    signal = first_line(lines, "signal_handler(signum=")
    finalized_before_cleanup = bool(finalized and not (
        (signal and signal < finalized) or (destructor and destructor < finalized)
    ))
    result = {
        "client_initialized": bool(initialized),
        "client_created_member_log": bool(created),
        "client_finalized": bool(finalized),
        "client_finalized_before_cleanup": finalized_before_cleanup,
        "initialized_line": initialized,
        "created_line": created,
        "finalized_line": finalized,
        "destructor_line": destructor,
        "signal_line": signal,
        "result": "PASS" if initialized and created and not finalized_before_cleanup else "EXPLORE_ACTION_CLIENT_LIFETIME_LOST",
    }
    Path(args.output_json).write_text(json.dumps(result, indent=2, sort_keys=True), encoding="utf-8")
    print(json.dumps(result, indent=2, sort_keys=True))
    raise SystemExit(0 if result["result"] == "PASS" else 68)


if __name__ == "__main__":
    main()
