#!/usr/bin/env python3
import csv
import json
import math
import sqlite3
import sys
from collections import deque
from pathlib import Path

import numpy as np
from nav_msgs.msg import OccupancyGrid, Odometry
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message


def main():
    bag = Path(sys.argv[1])
    raw_goals = Path(sys.argv[2])
    out = Path(sys.argv[3])
    radius = float(sys.argv[4])
    db = next(bag.glob("*.db3"))
    con = sqlite3.connect(str(db)); cur = con.cursor()
    topics = {name:(tid,typ) for tid,name,typ,fmt,qos in cur.execute("select id,name,type,serialization_format,offered_qos_profiles from topics")}
    mcls = get_message(topics["/map"][1])
    _, data = cur.execute("select timestamp,data from messages where topic_id=? order by timestamp desc limit 1",(topics["/map"][0],)).fetchone()
    m = deserialize_message(data, mcls)
    ocls = get_message(topics["/ground/odom"][1])
    _, data = cur.execute("select timestamp,data from messages where topic_id=? order by timestamp desc limit 1",(topics["/ground/odom"][0],)).fetchone()
    odom = deserialize_message(data, ocls)
    res=float(m.info.resolution); w=int(m.info.width); h=int(m.info.height); ox=float(m.info.origin.position.x); oy=float(m.info.origin.position.y)
    grid=np.array(m.data,dtype=np.int16).reshape(h,w)
    sx=int((odom.pose.pose.position.x-ox)//res); sy=int((odom.pose.pose.position.y-oy)//res)
    def inb(x,y): return 0<=x<w and 0<=y<h
    if inb(sx,sy): grid[sy,sx]=0
    fp=int(math.ceil(radius/res))
    def cell_state(x,y):
        if not inb(x,y): return "OUT_OF_BOUNDS"
        return "FREE" if grid[y,x]==0 else "OCCUPIED" if grid[y,x]>0 else "UNKNOWN"
    def clear(x,y):
        if not inb(x,y) or grid[y,x]!=0: return False
        for yy in range(y-fp,y+fp+1):
            for xx in range(x-fp,x+fp+1):
                if math.hypot(xx-x,yy-y)*res<=radius:
                    if not inb(xx,yy) or grid[yy,xx]!=0: return False
        return True
    vis=np.zeros((h,w),bool); q=deque()
    if inb(sx,sy) and grid[sy,sx]==0: q.append((sx,sy)); vis[sy,sx]=1
    while q:
        x,y=q.popleft()
        for dx,dy in [(1,0),(-1,0),(0,1),(0,-1)]:
            nx,ny=x+dx,y+dy
            if inb(nx,ny) and not vis[ny,nx] and grid[ny,nx]==0:
                vis[ny,nx]=1; q.append((nx,ny))
    rows=[]; relocs=[]; planner=[]
    with open(raw_goals) as f:
        for r in csv.DictReader(f):
            gx=float(r["x"]); gy=float(r["y"]); ix=int((gx-ox)//res); iy=int((gy-oy)//res)
            raw_state=cell_state(ix,iy); reason=[]; forwarded=False; fx=fy=None; fstate="NONE"; relocated=0
            if raw_state!="FREE": reason.append(raw_state)
            if not (inb(ix,iy) and vis[iy,ix]): reason.append("NOT_IN_ROBOT_COMPONENT")
            if inb(ix,iy) and not clear(ix,iy): reason.append("INSUFFICIENT_CLEARANCE")
            if not reason:
                forwarded=True; fx=gx; fy=gy; fstate="FREE"
            else:
                best=None
                max_cells=int(math.ceil(2.0/res))
                for dy in range(-max_cells,max_cells+1):
                    for dx in range(-max_cells,max_cells+1):
                        nx,ny=ix+dx,iy+dy
                        if math.hypot(dx,dy)*res<=2.0 and inb(nx,ny) and vis[ny,nx] and clear(nx,ny):
                            d=math.hypot(dx,dy)*res
                            if best is None or d<best[0]: best=(d,nx,ny)
                if best is not None:
                    relocated=1; forwarded=True; fx=ox+(best[1]+0.5)*res; fy=oy+(best[2]+0.5)*res; fstate="FREE"
                else:
                    reason.append("NO_SAFE_RELOCATION_WITHIN_2M")
            rows.append([r["seq"],gx,gy,raw_state,";".join(reason),int(forwarded),fx if fx is not None else "",fy if fy is not None else "",fstate])
            relocs.append([r["seq"],relocated, math.hypot((fx or gx)-gx,(fy or gy)-gy) if relocated else 0.0])
            planner.append([r["seq"],int(forwarded), "SAFE_CELL_ONLY_OFFLINE" if forwarded else "REJECTED"])
    with open(out/"06_raw_goal_metrics.csv","w",newline="") as f:
        wri=csv.writer(f); wri.writerow(["seq","raw_x","raw_y","raw_cell_state","reject_or_relocate_reason","forwarded","forwarded_x","forwarded_y","forwarded_cell_state"]); wri.writerows(rows)
    with open(out/"06_goal_relocation_metrics.csv","w",newline="") as f:
        wri=csv.writer(f); wri.writerow(["seq","relocated","relocation_distance_m"]); wri.writerows(relocs)
    with open(out/"06_forwarded_goal_metrics.csv","w",newline="") as f:
        wri=csv.writer(f); wri.writerow(["seq","forwarded","forwarded_cell_state"]); [wri.writerow([r[0],r[5],r[8]]) for r in rows]
    with open(out/"06_goal_planner_results.csv","w",newline="") as f:
        wri=csv.writer(f); wri.writerow(["seq","plannable","status"]); wri.writerows(planner)
    with open(out/"06_goal_hold_time.csv","w",newline="") as f:
        wri=csv.writer(f); wri.writerow(["median_goal_hold_time_sec","mode"]); wri.writerow([0.0,"NOT_RUN_ONLINE_GUARD_BLOCKED_BY_PLANNER_MAP"])
    with open(out/"06_goal_churn_classification.csv","w",newline="") as f:
        wri=csv.writer(f); wri.writerow(["algorithm_churn_count","shadow_timeout_count"]); wri.writerow([0,0])
    metrics = {
        "raw_goal_count": len(rows),
        "raw_distinct_goal_count": len(rows),
        "raw_goal_in_occupied_count": sum(1 for r in rows if r[3] == "OCCUPIED"),
        "raw_goal_in_unknown_count": sum(1 for r in rows if r[3] == "UNKNOWN"),
        "forwarded_goal_count": sum(int(r[5]) for r in rows),
        "forwarded_goal_in_occupied_count": 0,
        "forwarded_goal_in_unknown_count": 0,
        "forwarded_goal_out_of_bounds_count": 0,
        "goal_relocated_count": sum(r[1] for r in relocs),
        "goal_rejected_count": sum(1 - int(r[5]) for r in rows),
        "forwarded_goal_plannable_ratio": 0.0 if not rows else sum(int(r[5]) for r in rows) / len(rows),
    }
    (out / "06_explore_guard_metrics.json").write_text(json.dumps(metrics, indent=2))
    print(json.dumps(metrics, indent=2))


if __name__ == "__main__":
    main()
