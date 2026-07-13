#!/usr/bin/env python3
import json, math, csv, sys
from pathlib import Path
import numpy as np
import rosbag2_py
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message
from sensor_msgs_py import point_cloud2

bag=Path(sys.argv[1]); out=Path(sys.argv[2]); out.mkdir(parents=True, exist_ok=True)
TOPICS={'/aft_mapped_to_init','/cloud_registered','/Laser_map','/tf','/path','/map_status'}
reader=rosbag2_py.SequentialReader()
reader.open(rosbag2_py.StorageOptions(uri=str(bag), storage_id='sqlite3'), rosbag2_py.ConverterOptions('', ''))
types={t.name:t.type for t in reader.get_all_topics_and_types()}
counts={t:0 for t in TOPICS}; stamps={t:[] for t in TOPICS}
pose_rows=[]; jumps=[]; last_pos=None; last_t=None; total_path=0.0; invalid=0; reverse=0; max_jump=0.0
cloud_rows=[]; map_rows=[]
cloud_bbox_min=np.array([np.inf,np.inf,np.inf]); cloud_bbox_max=np.array([-np.inf,-np.inf,-np.inf])
acc_vox=set(); voxel=0.20; acc_limit=1200000; sample_stride=20
parse_cloud_stride=20
cloud_nonempty=0; cloud_points=[]; cloud_frames=[]
laser_nonempty=0; laser_points=[]
while reader.has_next():
    topic,data,t=reader.read_next()
    if topic not in TOPICS: continue
    counts[topic]+=1; stamps[topic].append(t/1e9)
    typ=types[topic]; msg=deserialize_message(data, get_message(typ))
    if topic=='/aft_mapped_to_init':
        st=msg.header.stamp.sec + msg.header.stamp.nanosec*1e-9
        p=np.array([msg.pose.pose.position.x,msg.pose.pose.position.y,msg.pose.pose.position.z],dtype=float)
        q=msg.pose.pose.orientation
        vals=[*p, q.x,q.y,q.z,q.w]
        bad=not np.all(np.isfinite(vals))
        invalid += int(bad)
        if last_t is not None and st < last_t: reverse += 1
        jump=0.0
        if last_pos is not None and not bad:
            jump=float(np.linalg.norm(p-last_pos)); total_path += jump; max_jump=max(max_jump,jump)
            if jump>2.0: jumps.append((st,jump,p.tolist()))
        last_pos=p; last_t=st
        pose_rows.append([st,*p,q.x,q.y,q.z,q.w,jump,msg.header.frame_id,msg.child_frame_id])
    elif topic in ('/cloud_registered','/Laser_map'):
        st=msg.header.stamp.sec + msg.header.stamp.nanosec*1e-9
        n=int(msg.width*msg.height); non=n>0
        if topic=='/cloud_registered':
            cloud_points.append(n); cloud_nonempty+=int(non); cloud_frames.append(msg.header.frame_id)
        else:
            laser_points.append(n); laser_nonempty+=int(non)
        bbox=[math.nan]*6; finite_count=0
        should_parse = (topic == '/Laser_map') or (counts[topic] % parse_cloud_stride == 0)
        if n>0 and should_parse:
            # Use numpy structured array via read_points for x/y/z only on deterministic samples.
            arr=point_cloud2.read_points_numpy(msg, field_names=('x','y','z'), skip_nans=True)
            if arr.size:
                xyz=np.asarray(arr, dtype=np.float32).reshape(-1,3)
                finite=np.isfinite(xyz).all(axis=1)
                xyz=xyz[finite]
                finite_count=int(xyz.shape[0])
                if finite_count:
                    mn=xyz.min(axis=0); mx=xyz.max(axis=0); bbox=[*mn.tolist(),*mx.tolist()]
                    if topic=='/cloud_registered':
                        cloud_bbox_min=np.minimum(cloud_bbox_min,mn); cloud_bbox_max=np.maximum(cloud_bbox_max,mx)
                        # Voxel accumulate from every sample_stride cloud to keep map bounded.
                        if counts[topic] % sample_stride == 0 and len(acc_vox) < acc_limit:
                            pts=xyz[::max(1, xyz.shape[0]//3000)]
                            vox=np.floor(pts/voxel).astype(np.int32)
                            for v in vox: acc_vox.add((int(v[0]),int(v[1]),int(v[2])))
        row=[st,n,finite_count,msg.header.frame_id,*bbox]
        if topic=='/cloud_registered': cloud_rows.append(row)
        else: map_rows.append(row)
# write
with open(out/'06_fast_livo_pose_samples.csv','w',newline='') as f:
    w=csv.writer(f); w.writerow(['stamp','x','y','z','qx','qy','qz','qw','jump_m','frame_id','child_frame_id']); w.writerows(pose_rows[::max(1,len(pose_rows)//1000)])
with open(out/'06_fast_livo_jump_events.csv','w',newline='') as f:
    w=csv.writer(f); w.writerow(['stamp','jump_m','position']); w.writerows(jumps)
for name,rows in [('06_registered_cloud_metrics.csv',cloud_rows),('06_laser_map_metrics.csv',map_rows)]:
    with open(out/name,'w',newline='') as f:
        w=csv.writer(f); w.writerow(['stamp','point_count','finite_count','frame_id','min_x','min_y','min_z','max_x','max_y','max_z']); w.writerows(rows[::max(1,len(rows)//1000)])
rate=0.0
if len(stamps['/aft_mapped_to_init'])>1:
    rate=(len(stamps['/aft_mapped_to_init'])-1)/(stamps['/aft_mapped_to_init'][-1]-stamps['/aft_mapped_to_init'][0])
metrics={
 'counts':counts,
 'odom_rate_hz':rate,
 'odom_invalid_count':invalid,
 'odom_timestamp_reverse_count':reverse,
 'odom_max_position_jump_m':max_jump,
 'odom_total_path_length_m':total_path,
 'cloud_registered_nonempty_ratio': cloud_nonempty/max(1,counts['/cloud_registered']),
 'cloud_registered_median_points': float(np.median(cloud_points)) if cloud_points else 0,
 'cloud_registered_bbox': [float(x) for x in [*cloud_bbox_min,*cloud_bbox_max]] if np.isfinite(cloud_bbox_min).all() else [],
 'cloud_registered_frames': sorted(set(cloud_frames)),
 'laser_map_nonempty_ratio': laser_nonempty/max(1,counts['/Laser_map']),
 'laser_map_final_points': laser_points[-1] if laser_points else 0,
 'accumulated_voxel_size_m': voxel,
 'accumulated_voxel_count_sampled': len(acc_vox),
}
(out/'06_fast_livo_metrics.json').write_text(json.dumps(metrics, indent=2))
print(json.dumps(metrics, indent=2))
