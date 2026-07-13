#!/usr/bin/env python3
import json, sqlite3, sys
from pathlib import Path
import numpy as np
from rclpy.serialization import deserialize_message
from rosidl_runtime_py.utilities import get_message
bag=Path(sys.argv[1]); out=Path(sys.argv[2]); db=next(bag.glob('*.db3'))
con=sqlite3.connect(str(db)); cur=con.cursor(); topics={name:(tid,typ) for tid,name,typ,fmt,off in cur.execute('select id,name,type,serialization_format,offered_qos_profiles from topics')}
counts={name:cur.execute('select count(*) from messages where topic_id=?',(tid,)).fetchone()[0] for name,(tid,typ) in topics.items()}
metrics={'counts':counts}
if '/map' in topics and counts.get('/map',0)>0:
 tid,typ=topics['/map']; cls=get_message(typ); data=cur.execute('select data from messages where topic_id=? order by timestamp desc limit 1',(tid,)).fetchone()[0]; msg=deserialize_message(data,cls); arr=np.array(msg.data,dtype=np.int16); total=arr.size
 metrics.update({'adapter_map_resolution_m':msg.info.resolution,'adapter_map_width':msg.info.width,'adapter_map_height':msg.info.height,'adapter_map_unknown_ratio':float(np.sum(arr<0)/total),'adapter_map_free_ratio':float(np.sum(arr==0)/total),'adapter_map_occupied_ratio':float(np.sum(arr>=100)/total),'adapter_map_unknown_cells':int(np.sum(arr<0)),'adapter_map_free_cells':int(np.sum(arr==0)),'adapter_map_occupied_cells':int(np.sum(arr>=100))})
if '/ground/odom' in topics and counts.get('/ground/odom',0)>0:
 tid,typ=topics['/ground/odom']; cls=get_message(typ); invalid=rev=0; last=None
 for ts,data in cur.execute('select timestamp,data from messages where topic_id=? order by timestamp',(tid,)):
  msg=deserialize_message(data,cls); st=msg.header.stamp.sec+msg.header.stamp.nanosec*1e-9; p=msg.pose.pose.position; q=msg.pose.pose.orientation
  vals=[p.x,p.y,p.z,q.x,q.y,q.z,q.w]; invalid+=int(not np.all(np.isfinite(vals))); rev+=int(last is not None and st<last); last=st
 metrics.update({'ground_odom_invalid_count':invalid,'ground_odom_timestamp_reverse_count':rev})
outp=out/'07_adapter_metrics.json'; outp.write_text(json.dumps(metrics,indent=2)); print(json.dumps(metrics,indent=2))
