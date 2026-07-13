#!/usr/bin/env python3
import csv, json, math, sqlite3, sys, heapq
from pathlib import Path
import numpy as np
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message
from sensor_msgs_py import point_cloud2
bag=Path(sys.argv[1]); out=Path(sys.argv[2]); out.mkdir(parents=True,exist_ok=True)
db=next(bag.glob('*.db3')); con=sqlite3.connect(str(db)); cur=con.cursor()
topics={name:(tid,typ) for tid,name,typ,fmt,off in cur.execute('select id,name,type,serialization_format,offered_qos_profiles from topics')}
# Load odom full
odom=[]
tid,typ=topics['/aft_mapped_to_init']; cls=get_message(typ)
for ts,data in cur.execute('select timestamp,data from messages where topic_id=? order by timestamp',(tid,)):
    m=deserialize_message(data,cls); st=m.header.stamp.sec+m.header.stamp.nanosec*1e-9
    odom.append((st,np.array([m.pose.pose.position.x,m.pose.pose.position.y,m.pose.pose.position.z],float)))
ot=np.array([x[0] for x in odom]); op=np.array([x[1] for x in odom])
# map bounds based on odom +/- 25m
res=0.25; margin=25.0
minx=float(op[:,0].min()-margin); maxx=float(op[:,0].max()+margin); miny=float(op[:,1].min()-margin); maxy=float(op[:,1].max()+margin)
w=int(math.ceil((maxx-minx)/res)); h=int(math.ceil((maxy-miny)/res))
logodds=np.zeros((h,w),dtype=np.int16); obs=np.zeros((h,w),dtype=np.uint16)
def cell(x,y): return int((x-minx)//res), int((y-miny)//res)
def inb(ix,iy): return 0<=ix<w and 0<=iy<h
def ray(ix0,iy0,ix1,iy1):
    dx=abs(ix1-ix0); dy=abs(iy1-iy0); sx=1 if ix0<ix1 else -1; sy=1 if iy0<iy1 else -1; err=dx-dy; x=ix0; y=iy0
    while True:
        yield x,y
        if x==ix1 and y==iy1: break
        e2=2*err
        if e2>-dy: err-=dy; x+=sx
        if e2<dx: err+=dx; y+=sy
cloud_tid,cloud_typ=topics['/cloud_registered']; cloud_cls=get_message(cloud_typ)
n=cur.execute('select count(*) from messages where topic_id=?',(cloud_tid,)).fetchone()[0]
clouds_used=0; endpoints=0; hits=0; frees=0; z_stats=[]
for off in range(0,n,10):
    rec=cur.execute('select timestamp,data from messages where topic_id=? order by timestamp limit 1 offset ?', (cloud_tid,off)).fetchone()
    if not rec: continue
    ts,data=rec; msg=deserialize_message(data,cloud_cls); st=msg.header.stamp.sec+msg.header.stamp.nanosec*1e-9
    j=int(np.argmin(np.abs(ot-st))); p=op[j]
    arr=point_cloud2.read_points_numpy(msg, field_names=('x','y','z'), skip_nans=True)
    if not arr.size: continue
    xyz=np.asarray(arr,dtype=np.float32).reshape(-1,3); xyz=xyz[np.isfinite(xyz).all(axis=1)]
    if xyz.size==0: continue
    rel=xyz-p; dxy=np.linalg.norm(rel[:,:2],axis=1); dz=rel[:,2]
    keep=(dxy>0.8)&(dxy<20.0)&(dz>-0.8)&(dz<2.2)
    xyz=xyz[keep]; dxy=dxy[keep]; dz=dz[keep]
    if xyz.shape[0]>2500: xyz=xyz[::max(1,xyz.shape[0]//2500)]; dz=dz[::max(1,dz.shape[0]//2500)]
    if xyz.size==0: continue
    z_stats.extend(np.percentile(dz,[1,50,99]).tolist()); clouds_used+=1
    ix0,iy0=cell(p[0],p[1])
    if inb(ix0,iy0): logodds[iy0,ix0]-=4; obs[iy0,ix0]+=1
    for q,rz in zip(xyz,dz):
        ix1,iy1=cell(float(q[0]),float(q[1]));
        if not inb(ix1,iy1) or not inb(ix0,iy0): continue
        cells=list(ray(ix0,iy0,ix1,iy1));
        for ix,iy in cells[:-1:2]:
            if inb(ix,iy): logodds[iy,ix]-=1; obs[iy,ix]+=1; frees+=1
        if 0.18 <= rz <= 1.8:
            logodds[iy1,ix1]+=5; obs[iy1,ix1]+=1; hits+=1
        else:
            logodds[iy1,ix1]-=1; obs[iy1,ix1]+=1
        endpoints+=1
# classify
occ=(logodds>=3)&(obs>=1); free=(logodds<=-2)&(~occ); grid=np.full((h,w),-1,dtype=np.int16); grid[free]=0; grid[occ]=100
# robot component
sx,sy=cell(op[0,0],op[0,1]);
if inb(sx,sy): grid[sy,sx]=0; free[sy,sx]=True
from collections import deque
vis=np.zeros((h,w),bool); q=deque();
if inb(sx,sy) and grid[sy,sx]==0: q.append((sx,sy)); vis[sy,sx]=True
while q:
    x,y=q.popleft()
    for dx,dy in ((1,0),(-1,0),(0,1),(0,-1)):
        nx,ny=x+dx,y+dy
        if inb(nx,ny) and not vis[ny,nx] and grid[ny,nx]==0:
            vis[ny,nx]=True; q.append((nx,ny))
comp_cells=int(vis.sum()); comp_area=comp_cells*res*res
frontier=0
for y in range(1,h-1):
  for x in range(1,w-1):
    if grid[y,x]==0 and np.any(grid[y-1:y+2,x-1:x+2]==-1): frontier+=1
# goals and A*
def astar(start,goal):
    open=[(0,start)]; came={start:None}; g={start:0};
    while open:
      _,curp=heapq.heappop(open)
      if curp==goal: break
      x,y=curp
      for dx,dy in ((1,0),(-1,0),(0,1),(0,-1),(1,1),(1,-1),(-1,1),(-1,-1)):
        nx,ny=x+dx,y+dy
        if not inb(nx,ny) or grid[ny,nx]!=0: continue
        ng=g[curp]+math.hypot(dx,dy)
        if ng<g.get((nx,ny),1e18):
          g[(nx,ny)]=ng; heapq.heappush(open,(ng+math.hypot(goal[0]-nx,goal[1]-ny),(nx,ny))); came[(nx,ny)]=curp
    return goal in came, g.get(goal, math.inf)
ys,xs=np.where(vis); pts=list(zip(xs,ys)); start=(sx,sy)
# choose spread goals by angle/radius
cands=[]
for x,y in pts[::max(1,len(pts)//2000)]:
    dist=math.hypot(x-sx,y-sy)*res
    if dist>2.0: cands.append((dist,x,y))
cands=sorted(cands, reverse=True)[:80]
goals=[]
for dist,x,y in cands:
    if all(math.hypot(x-gx,y-gy)*res>3.0 for _,gx,gy,_ in goals): goals.append((dist,x,y,0))
    if len(goals)>=10: break
planner=[]; succ=0
for i,(dist,x,y,_) in enumerate(goals):
    ok,length=astar(start,(x,y)); succ+=int(ok); planner.append([i,minx+(x+0.5)*res,miny+(y+0.5)*res,dist,ok,length*res if ok else math.inf])
# save pgm/yaml/csv/json
with open(out/'08_projection_map.pgm','wb') as f:
    f.write(f'P5\n{w} {h}\n255\n'.encode()); img=np.where(grid==-1,205,np.where(grid==0,254,0)).astype(np.uint8); f.write(np.flipud(img).tobytes())
(out/'08_projection_map.yaml').write_text(f"image: 08_projection_map.pgm\nresolution: {res}\norigin: [{minx}, {miny}, 0.0]\nnegate: 0\noccupied_thresh: 0.65\nfree_thresh: 0.196\n")
with open(out/'09_goal_candidates.csv','w',newline='') as f:
    wcsv=csv.writer(f); wcsv.writerow(['id','x','y','distance_m','astar_success','path_length_m']); wcsv.writerows(planner)
unknown=int((grid==-1).sum()); freec=int((grid==0).sum()); occc=int((grid==100).sum()); total=w*h
metrics={'map_resolution_m':res,'map_width':w,'map_height':h,'map_unknown_ratio':unknown/total,'map_free_ratio':freec/total,'map_occupied_ratio':occc/total,'map_unknown_cells':unknown,'map_free_cells':freec,'map_occupied_cells':occc,'robot_free_component_cells':comp_cells,'robot_free_component_area_m2':comp_area,'frontier_cell_count':frontier,'clouds_used':clouds_used,'ray_endpoints_used':endpoints,'ray_hits':hits,'ray_free_updates':frees,'relative_z_percentile_samples':z_stats[:300],'planner_valid_goal_count':len(goals),'planner_success_count':succ,'planner_success_rate':succ/max(1,len(goals))}
(out/'08_map_metrics.json').write_text(json.dumps(metrics,indent=2)); print(json.dumps(metrics,indent=2))
