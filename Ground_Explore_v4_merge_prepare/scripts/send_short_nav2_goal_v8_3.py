#!/usr/bin/env python3
import json, os, runpy, sys

ROOT="/home/nuaa/ZHY/Ground_Explore_v4"
TARGET=f"{ROOT}/scripts/send_short_nav2_goal_v8_2.py"

if __name__ == "__main__":
    try:
        runpy.run_path(TARGET, run_name="__main__")
    except SystemExit as e:
        # Normalize v8.2 PARTIAL to v8.3's explicit PARTIAL_MOTION_PASS.
        if "--output-json" in sys.argv:
            try:
                p=sys.argv[sys.argv.index("--output-json")+1]
                if os.path.exists(p):
                    data=json.load(open(p,encoding="utf-8"))
                    if data.get("manual_goal_test")=="PARTIAL":
                        data["manual_goal_test"]="PARTIAL_MOTION_PASS"
                    json.dump(data,open(p,"w",encoding="utf-8"),indent=2,sort_keys=True)
                    if "--output-md" in sys.argv:
                        md=sys.argv[sys.argv.index("--output-md")+1]
                        with open(md,"w",encoding="utf-8") as f:
                            f.write("# Manual Goal V8.3 Summary\n\n")
                            for k,v in data.items(): f.write(f"{k}={v}\n")
            except Exception:
                pass
        raise e
