/**
 * File: relocalization_manager.h
 * 
 * Relocalization Manager for FAST-LIVO2
 * Implementation of global localization using dual-modality (vision + LiDAR)
 * Designed to recover from tracking loss during runtime
 * 
 * Algorithm: Two-stage matching (global coarse → local refinement)
 * ├─ Stage 1: Global feature coarse matching (Scan Context++ + ORB BoW)
 * └─ Stage 2: Local refinement (ICP for LiDAR, PnP-RANSAC for vision)
 *
 * Fusion: Multi-sensor verification and weighted fusion
 */

#ifndef FAST_LIVO_RELOCALIZATION_MANAGER_H_
#define FAST_LIVO_RELOCALIZATION_MANAGER_H_

#include <vector>
#include <memory>
#include <Eigen/Dense>
#include <opencv2/opencv.hpp>
#include <pcl/point_cloud.h>
#include <pcl/point_types.h>
#include <cv_bridge/cv_bridge.h>

// Forward declarations
class LoopDetector;
class ScanContextPlusPlus;
class VIOManager;

// Type aliases
using PointCloudXYZI = pcl::PointCloud<pcl::PointXYZI>;
using PointCloudXYZIPtr = PointCloudXYZI::Ptr;

/**
 * @struct KeyframeRecord
 * Lightweight database record for relocalization
 * Stores references to existing data managed by VIO/LIO managers
 */
struct KeyframeRecord {
  int id;                              // Keyframe sequence ID
  double timestamp;                    // ROS timestamp
  Eigen::Matrix3d pose_rot;            // Rotation matrix R_w2k
  Eigen::Vector3d pose_trans;          // Translation vector t_w2k
  
  // Feature descriptors (NOT storing raw image/cloud here to save memory)
  // Instead, stored in loop_detector and scan_context_detector
  
  // Redundant storage (pointer to actual data in VIO/LIO managers)
  cv::Mat orb_descriptors;             // ORB descriptor matrix (brief: 32-byte per feature)
  std::vector<cv::KeyPoint> orb_keypoints;  // ORB keypoint locations
  PointCloudXYZIPtr point_cloud;       // Point cloud in world frame
};

/**
 * @struct RelocationResult
 * Output structure from relocalize() method
 */
struct RelocationResult {
  bool success;                        // True if relocalization succeeded
  int matched_keyframe_id;             // ID of matched keyframe (-1 if failed)
  Eigen::Matrix3d rotation_estimate;   // Estimated rotation R_c2w
  Eigen::Vector3d translation_estimate; // Estimated translation t_c2w
  
  // Confidence metrics
  float confidence;                    // Overall confidence [0, 1]
  float vision_score;                  // Vision matching score
  float lidar_score;                   // LiDAR matching score
  int vision_inliers;                  // PnP inliers count
  int lidar_inliers;                   // ICP inliers count
  
  // Fusion info
  bool vision_valid;                   // Vision localization valid?
  bool lidar_valid;                    // LiDAR localization valid?
  bool sensors_consistent;             // Rotation/translation consistent?
};

/**
 * @struct RelocationParams
 * Configuration parameters for relocalization
 */
struct RelocationParams {
  // Global coarse matching
  int pc_top_candidates = 5;           // Top-5 candidates from PC matching
  int bow_top_candidates = 5;          // Top-5 candidates from BoW matching
  
  float pc_score_threshold = 0.4;      // PC similarity threshold
  float bow_score_threshold = 0.01;    // BoW similarity threshold
  
  // Local refinement: LiDAR ICP
  int icp_max_iterations = 20;         // Max ICP iterations (fast mode)
  float icp_fitness_threshold = 0.5;   // Fitness threshold for acceptance
  float icp_max_correspondence_dist = 1.0;  // Max correspondence distance (meters)
  
  // Local refinement: Vision PnP
  int pnp_min_matches = 20;            // Min feature matches for PnP
  float pnp_reprojection_error = 8.0;  // RANSAC reprojection error threshold (pixels)
  int pnp_ransac_iterations = 1000;    // RANSAC iterations
  float pnp_inlier_ratio_threshold = 0.3;  // Min inlier ratio for acceptance
  
  // Sensor fusion
  float rotation_consistency_threshold = 10.0;   // Max angle diff in degrees
  float translation_consistency_threshold = 0.5; // Max translation diff in meters
  
  float vision_weight = 0.5;           // Weight for vision in fusion (0-1)
  float lidar_weight = 0.5;            // Weight for LiDAR in fusion (0-1)
  
  // Tracking loss detection
  int min_tracked_features = 50;       // Min features to consider tracking healthy
  int loss_detection_frame_count = 3;  // N consecutive frames of poor tracking → loss
  double max_pose_velocity = 5.0;      // Max pose change per frame (pose jump detection)
  
  // Database management
  int max_keyframes_in_db = 2000;      // Max keyframes to keep in database
  bool use_sparse_database = true;     // Use sparse sampling of keyframes?
  int sparse_sampling_step = 5;        // Sample every N-th keyframe if sparse
};

/**
 * @class RelocationManager
 * Manages global localization and tracking recovery
 */
class RelocationManager {
 public:
  explicit RelocationManager(const RelocationParams &params = RelocationParams());
  ~RelocationManager() = default;

  /**
   * Add a keyframe to the relocalization database
   * Call this after each LIO/VIO keyframe is created
   */
  void addKeyframe(int id, double timestamp,
                   const Eigen::Matrix3d &rotation,
                   const Eigen::Vector3d &translation,
                   const cv::Mat &orb_descriptors,
                   const std::vector<cv::KeyPoint> &orb_keypoints,
                   const PointCloudXYZIPtr &cloud);

  /**
   * Main relocalization interface
   * Attempts to recover camera pose from current observation
   * Called when tracking is lost during runtime
   */
  bool relocalize(const cv::Mat &current_image,
                  const PointCloudXYZIPtr &current_cloud_body,
                  const Eigen::Quaterniond &last_valid_rotation,
                  const Eigen::Vector3d &last_valid_translation,
                  RelocationResult &result);

  /**
   * Check if tracking is currently lost
   * Heuristic: few features matched, unusual pose jump, or N consecutive frames of poor tracking
   */
  bool isTrackingLost(int num_tracked_features, 
                     double frame_time_interval,
                     const Eigen::Matrix3d &current_rot,
                     const Eigen::Matrix3d &last_rot,
                     const Eigen::Vector3d &current_trans,
                     const Eigen::Vector3d &last_trans);

  /**
   * Reset internal state after relocalization recovery
   */
  void reset();

  /**
   * Get database statistics
   */
  int getDatabaseSize() const { return static_cast<int>(keyframe_database_.size()); }
  
  void setLoopDetector(LoopDetector *detector) { loop_detector_ = detector; }
  void setScanContextDetector(ScanContextPlusPlus *detector) { scan_context_detector_ = detector; }

  // Getters/setters for parameters
  const RelocationParams &getParams() const { return params_; }
  void setParams(const RelocationParams &params) { params_ = params; }

 private:
  /**
   * Stage 1: Global coarse matching using existing feature descriptors
   * Returns top candidate keyframe IDs sorted by combined score
   */
  std::vector<int> getGlobalCandidates(const cv::Mat &current_image,
                                        const PointCloudXYZIPtr &current_cloud);

  /**
   * Stage 2a: Refine LiDAR localization using ICP
   * Input: candidate keyframe and current cloud
   * Output: rotation, translation, and fitness score
   */
  bool refineLiDARLocalization(const PointCloudXYZIPtr &candidate_cloud,
                                const PointCloudXYZIPtr &current_cloud,
                                Eigen::Matrix3d &rotation,
                                Eigen::Vector3d &translation,
                                int &inlier_count,
                                float &fitness_score);

  /**
   * Stage 2b: Refine vision localization using PnP-RANSAC
   * Input: candidate keyframe features and current image
   * Output: rotation, translation, and inlier count
   */
  bool refineVisionLocalization(const KeyframeRecord &candidate,
                                 const cv::Mat &current_image,
                                 Eigen::Matrix3d &rotation,
                                 Eigen::Vector3d &translation,
                                 int &inlier_count);

  /**
   * Stage 3: Verify multi-sensor consistency and fuse estimates
   * Check if vision and LiDAR estimates are close enough
   * If yes, return weighted average; if no, return more reliable estimate
   */
  bool verifyAndFuseSensors(const Eigen::Matrix3d &rotation_vision,
                             const Eigen::Vector3d &translation_vision,
                             int vision_inliers,
                             const Eigen::Matrix3d &rotation_lidar,
                             const Eigen::Vector3d &translation_lidar,
                             int lidar_inliers,
                             Eigen::Matrix3d &fused_rotation,
                             Eigen::Vector3d &fused_translation,
                             float &fused_confidence);

  /**
   * Utility: Quaternion to rotation matrix
   */
  static Eigen::Matrix3d quaternionToMatrix(const Eigen::Quaterniond &q);

  /**
   * Utility: Compute rotation difference in degrees
   */
  static double rotationDifference(const Eigen::Matrix3d &R1,
                                     const Eigen::Matrix3d &R2);

 private:
  RelocationParams params_;
  std::vector<KeyframeRecord> keyframe_database_;

  // Pointers to external managers (NOT owned by this class)
  LoopDetector *loop_detector_ = nullptr;
  ScanContextPlusPlus *scan_context_detector_ = nullptr;

  // Tracking loss detection state
  int consecutive_poor_tracking_frames_ = 0;
  Eigen::Matrix3d last_tracked_rotation_;
  Eigen::Vector3d last_tracked_translation_;
};

#endif // FAST_LIVO_RELOCALIZATION_MANAGER_H_

