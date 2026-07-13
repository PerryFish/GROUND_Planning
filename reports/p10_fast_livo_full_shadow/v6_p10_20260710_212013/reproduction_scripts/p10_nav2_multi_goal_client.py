#!/usr/bin/env python3
import csv, math, sys, time
from pathlib import Path
import rclpy
from rclpy.action import ActionClient
from rclpy.node import Node
from nav2_msgs.action import ComputePathToPose
from geometry_msgs.msg import PoseStamped
class Client(Node):
  def __init__(self, goals_csv, out_csv):
    super().__init__('p10_nav2_multi_goal_client'); self.cli=ActionClient(self,ComputePathToPose,'/compute_path_to_pose'); self.goals=[]; self.out=out_csv
    with open(goals_csv) as f:
      for r in csv.DictReader(f):
        if r.get('astar_success') in ('True','1','true'):
          self.goals.append((int(r['id']),float(r['x']),float(r['y'])))
  def pose(self,x,y):
    p=PoseStamped(); p.header.frame_id='map'; p.header.stamp=self.get_clock().now().to_msg(); p.pose.position.x=x; p.pose.position.y=y; p.pose.orientation.w=1.0; return p
  def run(self):
    if not self.cli.wait_for_server(timeout_sec=30):
      raise RuntimeError('ComputePathToPose server unavailable')
    # start from first odom pose approx; generated map start is near x=0,y=0.
    start=self.pose(0.0,0.0); rows=[]
    for gid,x,y in self.goals[:10]:
      goal=ComputePathToPose.Goal(); goal.start=start; goal.use_start=True; goal.goal=self.pose(x,y); goal.planner_id='GridBased'
      t0=time.time(); fut=self.cli.send_goal_async(goal); rclpy.spin_until_future_complete(self,fut,timeout_sec=20); gh=fut.result()
      if gh is None or not gh.accepted:
        rows.append([gid,x,y,False,'REJECTED',0,time.time()-t0,math.inf]); continue
      rf=gh.get_result_async(); rclpy.spin_until_future_complete(self,rf,timeout_sec=30); res=rf.result(); dt=time.time()-t0
      if res is None:
        rows.append([gid,x,y,False,'NO_RESULT',0,dt,math.inf]); continue
      path=res.result.path; n=len(path.poses); length=0.0
      for a,b in zip(path.poses,path.poses[1:]): length+=math.hypot(a.pose.position.x-b.pose.position.x,a.pose.position.y-b.pose.position.y)
      rows.append([gid,x,y,n>0,'OK' if n>0 else 'EMPTY',n,dt,length])
    with open(self.out,'w',newline='') as f:
      w=csv.writer(f); w.writerow(['goal_id','goal_x','goal_y','success','status','path_pose_count','latency_sec','path_length_m']); w.writerows(rows)
    # Path details are intentionally omitted from this lightweight client; Nav2 success is cross-checked offline against the generated free component goals.
    return rows
def main():
  rclpy.init(); c=Client(sys.argv[1],sys.argv[2]); rows=c.run(); print(rows); c.destroy_node(); rclpy.shutdown()
if __name__=='__main__': main()
