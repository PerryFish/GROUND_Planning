#!/usr/bin/env python3
"""
Simple ROS test node for the down-looking stereo processor.

Publishes a left/right image pair and a simple odometry message repeatedly,
subscribes to `/down_cam/disparity_vis` and `/down_cam/camera_cloud` to
capture a disparity image and log camera-frame cloud size for quick verification.

Params (rosparam or command-line remapping):
 - ~left_image: path to left image (default: ./test_left.png)
 - ~right_image: path to right image (default: ./test_right.png)
 - ~publish_rate: publish rate in Hz (default: 1)
 - ~frame_id: camera frame id for published images (default: "down_cam_camera")
 - ~left_topic: left image topic (default: "/down_cam/left/image_raw")
 - ~right_topic: right image topic (default: "/down_cam/right/image_raw")
 - ~odom_topic: odom topic to publish (default: "/aft_mapped_to_init")

Usage:
  rosrun fast_livo down_cam_test_node.py

The node will save a received disparity image to:
  $CATKIN_WS/src/FAST-LIVO2/test_outputs/disparity_received.png

"""
import os
import sys
import time
import rospy
import cv2
from sensor_msgs.msg import Image, PointCloud2
from nav_msgs.msg import Odometry
from cv_bridge import CvBridge


class DownCamTestNode(object):
    def __init__(self):
        rospy.init_node('down_cam_test_node', anonymous=True)

        self.left_image_path = rospy.get_param('~left_image',
                                              os.path.join(os.getcwd(), 'test_left.png'))
        self.right_image_path = rospy.get_param('~right_image',
                                               os.path.join(os.getcwd(), 'test_right.png'))
        self.publish_rate = rospy.get_param('~publish_rate', 1.0)
        self.frame_id = rospy.get_param('~frame_id', 'down_cam_camera')

        self.left_topic = rospy.get_param('~left_topic', '/down_cam/left/image_raw')
        self.right_topic = rospy.get_param('~right_topic', '/down_cam/right/image_raw')
        self.odom_topic = rospy.get_param('~odom_topic', '/aft_mapped_to_init')

        self.left_pub = rospy.Publisher(self.left_topic, Image, queue_size=1)
        self.right_pub = rospy.Publisher(self.right_topic, Image, queue_size=1)
        self.odom_pub = rospy.Publisher(self.odom_topic, Odometry, queue_size=1)

        self.disparity_topic = '/down_cam/disparity_vis'
        self.cam_cloud_topic = '/down_cam/camera_cloud'

        self.bridge = CvBridge()

        self.disparity_received = False
        self.disparity_save_path = os.path.join(os.getcwd(), 'test_outputs', 'disparity_received.png')
        os.makedirs(os.path.dirname(self.disparity_save_path), exist_ok=True)

        self.cam_cloud_received = False
        self.cam_cloud_point_count = 0

        rospy.Subscriber(self.disparity_topic, Image, self.disparity_cb, queue_size=1)
        rospy.Subscriber(self.cam_cloud_topic, PointCloud2, self.cam_cloud_cb, queue_size=1)

        # Try to load images now
        self.left_img = cv2.imread(self.left_image_path, cv2.IMREAD_UNCHANGED)
        self.right_img = cv2.imread(self.right_image_path, cv2.IMREAD_UNCHANGED)

        if self.left_img is None or self.right_img is None:
            rospy.logerr('Could not load test images: %s , %s', self.left_image_path, self.right_image_path)
            rospy.logerr('Place test images at those paths or set params ~left_image and ~right_image')
            sys.exit(1)

        rospy.loginfo('Loaded left image: %s (%s), right image: %s (%s)',
                      self.left_image_path, str(self.left_img.shape),
                      self.right_image_path, str(self.right_img.shape))

    def cam_cloud_cb(self, msg):
        # Count points roughly by dividing data size by point_step
        try:
            if msg.point_step > 0:
                count = len(msg.data) // msg.point_step
            else:
                count = 0
        except Exception as e:
            rospy.logwarn('Failed to count points: %s', e)
            count = 0

        self.cam_cloud_point_count = count
        self.cam_cloud_received = True
        rospy.loginfo('Received camera-frame cloud with ~%d points', count)

    def disparity_cb(self, msg):
        try:
            cv_img = self.bridge.imgmsg_to_cv2(msg, desired_encoding='passthrough')
        except Exception:
            cv_img = self.bridge.imgmsg_to_cv2(msg, desired_encoding='mono8')

        # Save once
        if not self.disparity_received:
            cv2.imwrite(self.disparity_save_path, cv_img)
            rospy.loginfo('Saved disparity image to %s', self.disparity_save_path)
            self.disparity_received = True

    def publish_loop(self):
        rate = rospy.Rate(self.publish_rate)
        seq = 0
        start = rospy.Time.now()
        while not rospy.is_shutdown() and seq < 5:
            t = rospy.Time.now()
            header = self.bridge.cv2_to_imgmsg(self.left_img).header
            header.stamp = t
            header.frame_id = self.frame_id

            left_msg = self.bridge.cv2_to_imgmsg(self.left_img, encoding='bgr8' if len(self.left_img.shape)==3 else 'mono8')
            left_msg.header.stamp = t
            left_msg.header.frame_id = self.frame_id

            right_msg = self.bridge.cv2_to_imgmsg(self.right_img, encoding='bgr8' if len(self.right_img.shape)==3 else 'mono8')
            right_msg.header.stamp = t
            right_msg.header.frame_id = self.frame_id

            self.left_pub.publish(left_msg)
            self.right_pub.publish(right_msg)

            # Publish a simple odom at origin
            odom = Odometry()
            odom.header.stamp = t
            odom.header.frame_id = 'camera_init'
            odom.child_frame_id = self.frame_id
            # identity pose
            odom.pose.pose.position.x = 0.0
            odom.pose.pose.position.y = 0.0
            odom.pose.pose.position.z = 0.0
            odom.pose.pose.orientation.x = 0.0
            odom.pose.pose.orientation.y = 0.0
            odom.pose.pose.orientation.z = 0.0
            odom.pose.pose.orientation.w = 1.0

            self.odom_pub.publish(odom)

            rospy.loginfo('Published test frame %d', seq)
            seq += 1
            rate.sleep()

        # After publishing, wait up to 10s for subscribers to reply
        wait_till = time.time() + 10.0
        while time.time() < wait_till and (not self.disparity_received or not self.cam_cloud_received) and not rospy.is_shutdown():
            rospy.loginfo_throttle(2.0, 'Waiting for disparity/camera_cloud (got disp=%s cloud=%s)',
                                  str(self.disparity_received), str(self.cam_cloud_received))
            time.sleep(0.5)

        rospy.loginfo('Test finished. disparity_received=%s, cam_cloud_received=%s, cam_cloud_points=%d',
                      self.disparity_received, self.cam_cloud_received, self.cam_cloud_point_count)


if __name__ == '__main__':
    try:
        node = DownCamTestNode()
        node.publish_loop()
    except rospy.ROSInterruptException:
        pass
