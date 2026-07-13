/* 
This file is part of FAST-LIVO2: Fast, Direct LiDAR-Inertial-Visual Odometry.

Developer: Chunran Zheng <zhengcr@connect.hku.hk>

For commercial use, please contact me at <zhengcr@connect.hku.hk> or
Prof. Fu Zhang at <fuzhang@hku.hk>.

This file is subject to the terms and conditions outlined in the 'LICENSE' file,
which is included as part of this source code package.
*/

#ifndef LIV_MAPPER_H
#define LIV_MAPPER_H

#include "IMU_Processing.h"
#include "ESDFMapPublisher.h"
#include "vio.h"
#include "preprocess.h"
#include "PoseGraphOptimizerConfig.h"
#include "PoseGraphOptimizer.h"
#include "loop_detector.h"
#include "KeyFrame.h"
#include "ros2_param_helper.h"
#if __has_include(<cv_bridge/cv_bridge.hpp>)
#include <cv_bridge/cv_bridge.hpp>
#else
#include <cv_bridge/cv_bridge.h>
#endif
#include <geometry_msgs/msg/pose_stamped.hpp>
#include <image_transport/image_transport.hpp>
#include <atomic>
#include <chrono>
#include <condition_variable>
#include <deque>
#include <functional>
#include <map>
#include <nav_msgs/msg/path.hpp>
#include <sensor_msgs/msg/nav_sat_fix.hpp>
#include <std_msgs/msg/bool.hpp>
#include <std_msgs/msg/int32_multi_array.hpp>
#include <thread>
#include <vikit/camera_loader.h>

class LIVMapper
{
public:
  struct PoseGraphLoopTask;

  LIVMapper(rclcpp::Node::SharedPtr &nh);
  ~LIVMapper();
  void initializeSubscribersAndPublishers(rclcpp::Node::SharedPtr &nh, image_transport::ImageTransport &it);
  void initializeComponents();
  void initializeFiles();
  void run();
  void gravityAlignment();
  void handleFirstFrame();
  void stateEstimationAndMapping();
  void handleVIO();
  void handleLIO();
  bool NeedNewKeyframe(double time_stamp, const Eigen::Vector3d &pos, const Eigen::Quaterniond &rot) const;
  void CommitKeyframeState(double time_stamp,
                           const Eigen::Vector3d &pos,
                           const Eigen::Quaterniond &rot,
                           const PointCloudXYZI::Ptr &keyframe_cloud,
                           const cv::Mat &keyframe_image);
  void savePCD();
  void processImu();
  
  bool sync_packages(LidarMeasureGroup &meas);
  void prop_imu_once(StatesGroup &imu_prop_state, const double dt, V3D acc_avr, V3D angvel_avr);
  void imu_prop_callback();
  void mapStatusTimerCallback();
  void transformLidar(const Eigen::Matrix3d rot, const Eigen::Vector3d t, const PointCloudXYZI::Ptr &input_cloud, PointCloudXYZI::Ptr &trans_cloud);
  void pointBodyToWorld(const PointType &pi, PointType &po);
 
  void RGBpointBodyToWorld(PointType const *const pi, PointType *const po);
  void standard_pcl_cbk(const sensor_msgs::msg::PointCloud2::ConstSharedPtr &msg);
  void livox_pcl_cbk(const livox_ros_driver2::msg::CustomMsg::ConstSharedPtr &msg_in);
  void imu_cbk(const sensor_msgs::msg::Imu::ConstSharedPtr &msg_in);
  void img_cbk(const sensor_msgs::msg::Image::ConstSharedPtr &msg_in);
  void gnss_pose_cbk(const geometry_msgs::msg::PoseStamped::ConstSharedPtr &msg);
  void gnss_fix_cbk(const sensor_msgs::msg::NavSatFix::ConstSharedPtr &msg);
  void gnss_anomaly_cbk(const std_msgs::msg::Bool::ConstSharedPtr &msg);
  void gnss_raw_anomaly_cbk(const std_msgs::msg::Bool::ConstSharedPtr &msg);
  bool TryAddGNSSConstraintForKeyframe(ORB_SLAM3::KeyFrame *kf, double keyframe_time);
  void StartLoopClosureThread();
  void StopLoopClosureThread();
  void EnqueueLoopClosureTask(long unsigned int keyframe_id,
                              double time_stamp,
                              const cv::Mat &keyframe_image);
  void LoopClosureWorker();
  void ProcessLoopClosureTask(const PoseGraphLoopTask &task);
  void RequestPoseGraphFeedback(const std::string &source);
  void ApplyPendingPoseGraphFeedback();
  void publish_img_rgb(const image_transport::Publisher &pubImage, VIOManagerPtr vio_manager);
  void publish_frame_world(const rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr &pubLaserCloudFullRes, VIOManagerPtr vio_manager);
  void publish_visual_sub_map(const rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr &pubSubVisualMap);
  void publish_effect_world(const rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr &pubLaserCloudEffect, const std::vector<PointToPlane> &ptpl_list);
  void publish_odometry(const rclcpp::Publisher<nav_msgs::msg::Odometry>::SharedPtr &pubOdomAftMapped);
  void publish_mavros(const rclcpp::Publisher<geometry_msgs::msg::PoseStamped>::SharedPtr &mavros_pose_publisher);
  void publish_path(const rclcpp::Publisher<nav_msgs::msg::Path>::SharedPtr &pubPath);
  void readParameters(rclcpp::Node::SharedPtr &nh);
  bool getCorrectedOutputPose(Eigen::Matrix3d &Rwb, Eigen::Vector3d &twb);
  bool applyPoseGraphPoseObservationUpdate(const std::string &source);
  template <typename T> void set_posestamp(T &out);
  template <typename T> void pointBodyToWorld(const Eigen::Matrix<T, 3, 1> &pi, Eigen::Matrix<T, 3, 1> &po);
  template <typename T> Eigen::Matrix<T, 3, 1> pointBodyToWorld(const Eigen::Matrix<T, 3, 1> &pi);
  cv::Mat getImageFromMsg(const sensor_msgs::msg::Image::ConstSharedPtr &img_msg);

  std::mutex mtx_buffer, mtx_buffer_imu_prop;
  std::condition_variable sig_buffer;
  std::mutex mtx_down_cam;
  std::mutex mtx_gnss;
  std::mutex mtx_pose_graph;
  std::mutex mtx_loop_queue;
  std::condition_variable cv_loop_queue;

  SLAM_MODE slam_mode_;
  std::unordered_map<VOXEL_LOCATION, VoxelOctoTree *> voxel_map;
  
  string root_dir;
  string lid_topic, imu_topic, seq_name, img_topic;
  string down_cam_pcl_topic;
  V3D extT;
  M3D extR;

  int feats_down_size = 0, max_iterations = 0;

  double res_mean_last = 0.05;
  double gyr_cov = 0, acc_cov = 0, inv_expo_cov = 0;
  double blind_rgb_points = 0.0;
  double last_timestamp_lidar = -1.0, last_timestamp_imu = -1.0, last_timestamp_img = -1.0;
  double filter_size_surf_min = 0;
  double filter_size_pcd = 0;
  double _first_lidar_time = 0.0;
  double match_time = 0, solve_time = 0, solve_const_H_time = 0;
  double keyframe_time_thresh = 0.5;
  double keyframe_distance_thresh = 0.3;
  double keyframe_rotation_deg_thresh = 5.0;
  double last_keyframe_time = -1.0;
  Eigen::Vector3d last_keyframe_pos = Eigen::Vector3d::Zero();
  Eigen::Quaterniond last_keyframe_rot = Eigen::Quaterniond::Identity();
  bool has_last_keyframe = false;
  bool pending_keyframe_from_vio = false;
  double pending_keyframe_time = -1.0;

  // Pose Graph Optimizer Configuration
  ORB_SLAM3::PoseGraphOptimizerConfig pose_graph_config;

  // Pose graph runtime objects (minimal integration)
  std::unique_ptr<ORB_SLAM3::PoseGraphOptimizer> pose_graph_optimizer;
  std::unique_ptr<LoopDetector> orb_loop_detector;
  std::vector<ORB_SLAM3::KeyFrame*> pose_graph_keyframes;
  std::map<long unsigned int, PointCloudXYZI::Ptr> pose_graph_keyframe_clouds;
  std::map<long unsigned int, Eigen::Isometry3d> pose_graph_raw_keyframe_poses;
  std::vector<long unsigned int> orb_detector_to_kf_id;
  long unsigned int next_pose_graph_kf_id = 1;
  long unsigned int active_pose_graph_kf_id = 0;
  bool pose_graph_feedback_en = true;
  double pose_graph_feedback_pos_sigma = 0.5;
  double pose_graph_feedback_rot_sigma_deg = 5.0;
  double pose_graph_feedback_max_pos_residual = 2.0;
  double pose_graph_feedback_max_rot_residual_deg = 15.0;
  bool pose_graph_optimizer_timing_log_en = true;
  bool pose_graph_loop_timing_log_en = true;
  bool pose_graph_keyframe_count_log_en = true;
  bool pose_graph_loop_async_en = true;
  bool pose_graph_loop_icp_verify_en = true;
  int pose_graph_loop_queue_size = 5;
  int pose_graph_loop_detect_interval = 1;
  bool pending_pose_graph_feedback = false;
  std::string pending_pose_graph_feedback_source;

  struct PoseGraphLoopTask
  {
    long unsigned int keyframe_id = 0;
    double time_stamp = 0.0;
    cv::Mat image;
  };
  std::deque<PoseGraphLoopTask> loop_closure_tasks;
  std::thread loop_closure_thread;
  std::atomic<bool> loop_closure_thread_stop{false};

  std::string gnss_source = "fix";
  std::string gnss_pose_topic = "/gnss/pose";
  std::string gnss_fix_topic = "/mavros/global_position/raw/fix";
  std::string gnss_anomaly_topic = "/gnss/anomaly";
  std::string gnss_raw_anomaly_topic = "/gnss/anomaly_raw";
  double gnss_max_time_diff = 0.5;
  double gnss_monitor_stale_timeout = 2.0;
  bool use_gnss_monitor_gate = true;
  bool use_gnss_raw_gate = true;
  bool has_latest_gnss = false;
  bool has_gnss_monitor_status = false;
  bool has_gnss_raw_status = false;
  bool latest_gnss_latched_anomaly = true;
  bool latest_gnss_raw_anomaly = true;
  Eigen::Vector3d latest_gnss_position = Eigen::Vector3d::Zero();
  Eigen::Matrix3d latest_gnss_covariance = Eigen::Matrix3d::Identity();
  rclcpp::Time latest_gnss_stamp;
  rclcpp::Time latest_gnss_monitor_stamp;
  rclcpp::Time latest_gnss_raw_stamp;
  int latest_gnss_quality = 100;
  bool has_gnss_enu_origin = false;
  double gnss_origin_lat = 0.0;
  double gnss_origin_lon = 0.0;
  double gnss_origin_alt = 0.0;
  bool has_last_gnss_constraint = false;
  Eigen::Vector3d last_gnss_constraint_position = Eigen::Vector3d::Zero();
  double last_gnss_constraint_time = -1.0;

  bool lidar_map_inited = false, pcd_save_en = false, pub_effect_point_en = false, pose_output_en = false, ros_driver_fix_en = false, hilti_en = false;
  int pcd_save_interval = -1, pcd_index = 0;
  int pub_scan_num = 1;

  StatesGroup imu_propagate, latest_ekf_state;

  bool new_imu = false, state_update_flg = false, imu_prop_enable = true, ekf_finish_once = false;
  deque<sensor_msgs::msg::Imu> prop_imu_buffer;
  sensor_msgs::msg::Imu newest_imu;
  double latest_ekf_time;
  nav_msgs::msg::Odometry imu_prop_odom;
  rclcpp::Publisher<nav_msgs::msg::Odometry>::SharedPtr pubImuPropOdom;
  double imu_time_offset = 0.0;
  double lidar_time_offset = 0.0;

  bool gravity_align_en = false, gravity_align_finished = false;

  bool sync_jump_flag = false;

  bool lidar_pushed = false, imu_en, gravity_est_en, flg_reset = false, ba_bg_est_en = true;
  bool dense_map_en = false;
  int img_en = 1, imu_int_frame = 3;
  bool normal_en = true;
  bool exposure_estimate_en = false;
  bool down_cam_fusion_en = false;
  double exposure_time_init = 0.0;
  bool inverse_composition_en = false;
  bool raycast_en = false;
  int lidar_en = 1;
  // Logging flags read from ROS params (applied to VIOManager in initializeComponents)
  bool log_weight_flag = true;
  bool log_error_flag = true;
  bool log_time_flag = true;
  bool log_feat_voxel_eviction_flag = false;
  
  // Module enable/disable switches for testing individual components
  bool loop_detection_en = false;    // Loop detection module enable/disable
  bool relocalization_en = false;    // Relocalization module enable/disable
  bool pose_graph_en = false;        // Pose graph optimizer module enable/disable
  
  bool is_first_frame = false;
  int grid_size, patch_size, grid_n_width, grid_n_height, patch_pyrimid_level;
  double outlier_threshold;

  // Per-voxel VisualPoint generation limiter (applied in initializeComponents)
  bool voxel_gen_en = true;
  int voxel_gen_window_frames = 30;
  int voxel_gen_max_count = 10;
  int voxel_gen_cooldown_frames = 10;
  int voxel_gen_max_points_per_voxel = 6;
  int voxel_gen_max_new_points_per_frame = 120;
  double voxel_gen_min_shi_tomasi = 5.0;
  double voxel_gen_motion_trans_thresh = 0.10;
  double voxel_gen_motion_rot_deg_thresh = 5.0;
  int lio_lru_size = 1000000;
  int vio_feat_lru_size = 1000000;
  bool visual_en = true;  // 视觉检测功能开关
  int vg_min_tracked = 50;
  double vg_min_inlier_ratio = 0.3;
  double vg_max_mean_error = 1.0;
  double vg_min_contrast = 10.0;
  double vg_min_lap_var = 100.0;
  double vg_min_brightness = 30.0;
  double vg_max_brightness = 220.0;
  double vg_degraded_visual_weight = 0.1;
  double plot_time;
  int frame_cnt;
  double img_time_offset = 0.0;
  deque<PointCloudXYZI::Ptr> lid_raw_data_buffer;
  deque<double> lid_header_time_buffer;
  deque<sensor_msgs::msg::Imu::ConstSharedPtr> imu_buffer;
  deque<cv::Mat> img_buffer;
  deque<double> img_time_buffer;
  vector<pointWithVar> _pv_list;
  vector<double> extrinT;
  vector<double> extrinR;
  vector<double> cameraextrinT;
  vector<double> cameraextrinR;
  double IMG_POINT_COV;

  PointCloudXYZI::Ptr visual_sub_map;
  PointCloudXYZI::Ptr feats_undistort;
  PointCloudXYZI::Ptr feats_down_body;
  PointCloudXYZI::Ptr feats_down_world;
  PointCloudXYZI::Ptr pcl_w_wait_pub;
  PointCloudXYZI::Ptr pcl_wait_pub;
  PointCloudXYZRGB::Ptr pcl_wait_save;
  PointCloudXYZI::Ptr pcl_wait_save_intensity;

  ofstream fout_pre, fout_out, fout_pcd_pos, fout_points;

  pcl::VoxelGrid<PointType> downSizeFilterSurf;

  V3D euler_cur;

  LidarMeasureGroup LidarMeasures;
  StatesGroup _state;
  StatesGroup  state_propagat;

  nav_msgs::msg::Path path;
  nav_msgs::msg::Odometry odomAftMapped;
  geometry_msgs::msg::Quaternion geoQuat;
  geometry_msgs::msg::PoseStamped msg_body_pose;

  PreprocessPtr p_pre;
  ImuProcessPtr p_imu;
  VoxelMapManagerPtr voxelmap_manager;
  std::unique_ptr<ESDFMapPublisher> esdf_map_publisher;
  VIOManagerPtr vio_manager;

  rclcpp::Publisher<visualization_msgs::msg::Marker>::SharedPtr plane_pub;
  rclcpp::Publisher<visualization_msgs::msg::MarkerArray>::SharedPtr voxel_pub;
  rclcpp::Publisher<std_msgs::msg::Int32MultiArray>::SharedPtr pubMapStatus;
  std::shared_ptr<rclcpp::SubscriptionBase> sub_pcl;
  rclcpp::Subscription<sensor_msgs::msg::Imu>::SharedPtr sub_imu;
  rclcpp::Subscription<sensor_msgs::msg::Image>::SharedPtr sub_img;
  rclcpp::Subscription<sensor_msgs::msg::PointCloud2>::SharedPtr sub_down_cam_pcl;
  rclcpp::Subscription<geometry_msgs::msg::PoseStamped>::SharedPtr sub_gnss_pose;
  rclcpp::Subscription<sensor_msgs::msg::NavSatFix>::SharedPtr sub_gnss_fix;
  rclcpp::Subscription<std_msgs::msg::Bool>::SharedPtr sub_gnss_anomaly;
  rclcpp::Subscription<std_msgs::msg::Bool>::SharedPtr sub_gnss_raw_anomaly;
  rclcpp::TimerBase::SharedPtr map_status_timer;
  PointCloudXYZI::Ptr down_cam_world_map;
  rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr pubLaserCloudFullRes;
  rclcpp::Publisher<visualization_msgs::msg::MarkerArray>::SharedPtr pubNormal;
  rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr pubSubVisualMap;
  rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr pubLaserCloudEffect;
  rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr pubLaserCloudMap;
  rclcpp::Publisher<nav_msgs::msg::Odometry>::SharedPtr pubOdomAftMapped;
  rclcpp::Publisher<nav_msgs::msg::Path>::SharedPtr pubPath;
  rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr pubLaserCloudDyn;
  rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr pubLaserCloudDynRmed;
  rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr pubLaserCloudDynDbg;
  image_transport::Publisher pubImage;
  rclcpp::Publisher<geometry_msgs::msg::PoseStamped>::SharedPtr mavros_pose_publisher;
  rclcpp::TimerBase::SharedPtr imu_prop_timer;
  rclcpp::Node::SharedPtr node_;
  std::shared_ptr<tf2_ros::TransformBroadcaster> tf_broadcaster_;

  int frame_num = 0;
  double aver_time_consu = 0;
  double aver_time_icp = 0;
  double aver_time_map_inre = 0;
  bool colmap_output_en = false;

  void down_cam_pcl_cbk(const sensor_msgs::msg::PointCloud2::ConstSharedPtr &msg);
};
#endif
