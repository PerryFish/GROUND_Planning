#!/usr/bin/env python3
import csv, json, math, sqlite3, sys
from pathlib import Path
import numpy as np
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message
from sensor_msgs_py import point_cloud2
bag=Path(sys.argv[1]); out=Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True)
db=next(bag.glob('*.db3'))
con=sqlite3.connect(str(db)); cur=con.cursor()
topics={name:(tid,typ) for tid,name,typ,fmt,off in cur.execute('select id,name,type,serialization_format,offered_qos_profiles from topics')}
counts={name: cur.execute('select count(*) from messages where topic_id=?',(tid,)).fetchone()[0] for name,(tid,typ) in topics.items()}
# odom full metrics
pose_rows=[]; jumps=[]; invalid=reverse=0; total_path=0.0; max_jump=0.0; last_p=None; last_stamp=None
if '/aft_mapped_to_init' in topics:
  tid,typ=topics['/aft_mapped_to_init']; cls=get_message(typ)
  for ts,data in cur.execute('select timestamp,data from messages where topic_id=? order by timestamp',(tid,)):
    msg=deserialize_message(data, cls); st=msg.header.stamp.sec+msg.header.stamp.nanosec*1e-9
    p=np.array([msg.pose.pose.position.x,msg.pose.pose.position.y,msg.pose.pose.position.z],float); q=msg.pose.pose.orientation
    vals=[*p,q.x,q.y,q.z,q.w]; bad=not np.all(np.isfinite(vals)); invalid+=int(bad)
    if last_stamp is not None and st<last_stamp: reverse+=1
    jump=0.0
    if last_p is not None and not bad:
      jump=float(np.linalg.norm(p-last_p)); total_path+=jump; max_jump=max(max_jump,jump)
      if jump>2.0: jumps.append([st,jump,*p.tolist()])
    pose_rows.append([st,*p.tolist(),q.x,q.y,q.z,q.w,jump,msg.header.frame_id,msg.child_frame_id])
    last_p=p; last_stamp=st
# point clouds sampled
def sample_cloud(topic, stride=20):
  if topic not in topics: return {'rows':[], 'points':[], 'nonempty':0, 'bbox':[], 'frames':[]}
  tid,typ=topics[topic]; cls=get_message(typ); n=counts.get(topic,0); rows=[]; pts=[]; non=0; frames=[]
  bmin=np.array([np.inf,np.inf,np.inf]); bmax=np.array([-np.inf,-np.inf,-np.inf]); vox=set(); voxel=0.20
  for off in range(0,n,max(1,stride)):
    rec=cur.execute('select timestamp,data from messages where topic_id=? order by timestamp limit 1 offset ?', (tid,off)).fetchone()
    if rec is None: continue
    ts,data=rec; msg=deserialize_message(data, cls); st=msg.header.stamp.sec+msg.header.stamp.nanosec*1e-9
    pc=int(msg.width*msg.height); pts.append(pc); non+=int(pc>0); frames.append(msg.header.frame_id)
    bbox=[math.nan]*6; finite_count=0
    if pc>0:
      arr=point_cloud2.read_points_numpy(msg, field_names=('x','y','z'), skip_nans=True)
      if arr.size:
        xyz=np.asarray(arr,dtype=np.float32).reshape(-1,3); xyz=xyz[np.isfinite(xyz).all(axis=1)]; finite_count=int(xyz.shape[0])
        if finite_count:
          mn=xyz.min(axis=0); mx=xyz.max(axis=0); bbox=[*mn.tolist(),*mx.tolist()]
          bmin=np.minimum(bmin,mn); bmax=np.maximum(bmax,mx)
          if topic=='/cloud_registered':
            take=xyz[::max(1,xyz.shape[0]//5000)]
            for v in np.floor(take/voxel).astype(np.int32): vox.add(tuple(map(int,v)))
    rows.append([st,pc,finite_count,msg.header.frame_id,*bbox])
  bbox=[] if not np.isfinite(bmin).all() else [float(x) for x in [*bmin,*bmax]]
  return {'rows':rows,'points':pts,'nonempty':non,'bbox':bbox,'frames':sorted(set(frames)),'voxels':len(vox)}
cloud=sample_cloud('/cloud_registered',20); laser=sample_cloud('/Laser_map',1)
with open(out/'06_fast_livo_pose_samples.csv','w',newline='') as f:
  w=csv.writer(f); w.writerow(['stamp','x','y','z','qx','qy','qz','qw','jump_m','frame_id','child_frame_id']); w.writerows(pose_rows[::max(1,len(pose_rows)//1000)])
with open(out/'06_fast_livo_jump_events.csv','w',newline='') as f:
  w=csv.writer(f); w.writerow(['stamp','jump_m','x','y','z']); w.writerows(jumps)
for name, obj in [('06_registered_cloud_metrics.csv',cloud),('06_laser_map_metrics.csv',laser)]:
  with open(out/name,'w',newline='') as f:
    w=csv.writer(f); w.writerow(['stamp','point_count','finite_count','frame_id','min_x','min_y','min_z','max_x','max_y','max_z']); w.writerows(obj['rows'])
rate=0.0
if len(pose_rows)>1: rate=(len(pose_rows)-1)/(pose_rows[-1][0]-pose_rows[0][0])
metrics={'counts':counts,'odom_rate_hz':rate,'odom_invalid_count':invalid,'odom_timestamp_reverse_count':reverse,'odom_max_position_jump_m':max_jump,'odom_total_path_length_m':total_path,'cloud_registered_nonempty_ratio':(counts.get('/cloud_registered',0)/max(1,counts.get('/cloud_registered',0)) if counts.get('/cloud_registered',0) else 0),'cloud_registered_sample_nonempty_ratio':cloud['nonempty']/max(1,len(cloud['rows'])),'cloud_registered_median_points_sampled':float(np.median(cloud['points'])) if cloud['points'] else 0,'cloud_registered_bbox_sampled':cloud['bbox'],'cloud_registered_frames_sampled':cloud['frames'],'laser_map_nonempty_ratio':laser['nonempty']/max(1,counts.get('/Laser_map',0)) if counts.get('/Laser_map',0) else 0,'laser_map_final_points_sampled':laser['points'][-1] if laser['points'] else 0,'accumulated_voxel_size_m':0.20,'accumulated_voxel_count_sampled':cloud['voxels']}
(out/'06_fast_livo_metrics.json').write_text(json.dumps(metrics,indent=2))
print(json.dumps(metrics,indent=2))
