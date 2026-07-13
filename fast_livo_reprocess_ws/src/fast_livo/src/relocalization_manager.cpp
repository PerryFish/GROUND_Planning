/**
 * File: relocalization_manager.cpp
 * 
 * Implementation of RelocationManager for FAST-LIVO2
 */

#include "relocalization_manager.h"
#include "loop_detector.h"
#include "scan_context_plusplus.h"

#include <rclcpp/rclcpp.hpp>
#include <opencv2/core.hpp>
#include <opencv2/calib3d.hpp>
#include <opencv2/features2d.hpp>
#include <pcl/registration/icp.h>
#include <pcl/registration/icp_nl.h>
#include <pcl/filters/voxel_grid.h>
#include <pcl/kdtree/kdtree_flann.h>
#include <Eigen/SVD>
#include <cmath>
#include <algorithm>
#include <iostream>

RelocationManager::RelocationManager(const RelocationParams &params)
  : params_(params),
    last_tracked_rotation_(Eigen::Matrix3d::Identity()),
    last_tracked_translation_(Eigen::Vector3d::Zero())
{
  RCLCPP_INFO(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Initialized with database capacity: %d keyframes",
           params_.max_keyframes_in_db);
}

void RelocationManager::addKeyframe(int id, double timestamp,
                                     const Eigen::Matrix3d &rotation,
                                     const Eigen::Vector3d &translation,
                                     const cv::Mat &orb_descriptors,
                                     const std::vector<cv::KeyPoint> &orb_keypoints,
                                     const PointCloudXYZIPtr &cloud)
{
  // Apply sparse sampling if enabled
  bool should_add = true;
  if (params_.use_sparse_database && !keyframe_database_.empty())
  {
    if ((id % params_.sparse_sampling_step) != 0)
      should_add = false;
  }

  if (!should_add)
    return;

  KeyframeRecord record;
  record.id = id;
  record.timestamp = timestamp;
  record.pose_rot = rotation;
  record.pose_trans = translation;
  record.orb_descriptors = orb_descriptors.clone();
  record.orb_keypoints = orb_keypoints;
  record.point_cloud = cloud;

  keyframe_database_.push_back(record);

  // Manage database size
  if (static_cast<int>(keyframe_database_.size()) > params_.max_keyframes_in_db)
  {
    int overflow = keyframe_database_.size() - params_.max_keyframes_in_db;
    keyframe_database_.erase(keyframe_database_.begin(),
                             keyframe_database_.begin() + overflow);
  }
}

bool RelocationManager::isTrackingLost(int num_tracked_features,
                                        double frame_time_interval,
                                        const Eigen::Matrix3d &current_rot,
                                        const Eigen::Matrix3d &last_rot,
                                        const Eigen::Vector3d &current_trans,
                                        const Eigen::Vector3d &last_trans)
{
  // Heuristic 1: Too few tracked features
  if (num_tracked_features < params_.min_tracked_features)
  {
    ++consecutive_poor_tracking_frames_;
  }
  else
  {
    consecutive_poor_tracking_frames_ = 0;
  }

  if (consecutive_poor_tracking_frames_ >= params_.loss_detection_frame_count)
  {
    RCLCPP_WARN(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Tracking lost: insufficient features (%d < %d)",
             num_tracked_features, params_.min_tracked_features);
    return true;
  }

  // Heuristic 2: Abnormal pose jump (sudden large rotation/translation)
  double rot_diff = rotationDifference(current_rot, last_rot);
  double trans_diff = (current_trans - last_trans).norm();

  if (frame_time_interval > 1e-6)
  {
    double pose_velocity = trans_diff / frame_time_interval;
    if (pose_velocity > params_.max_pose_velocity)
    {
      RCLCPP_WARN(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Tracking lost: abnormal pose jump "
               "(velocity=%.2f m/s > %.2f m/s, rotation_diff=%.1f deg)",
               pose_velocity, params_.max_pose_velocity, rot_diff);
      consecutive_poor_tracking_frames_ = params_.loss_detection_frame_count; // Mark as lost
      return true;
    }
  }

  return false;
}

std::vector<int> RelocationManager::getGlobalCandidates(const cv::Mat &current_image,
                                                        const PointCloudXYZIPtr &current_cloud)
{
  std::vector<int> candidate_ids;

  if (keyframe_database_.empty())
    return candidate_ids;

  // Get candidates from Scan Context++ (PC descriptor)
  if (scan_context_detector_)
  {
    ScanContextLoopResult sc_result;
    scan_context_detector_->addScanAndDetect(current_cloud, 0.0, sc_result);

    if (sc_result.pc_similarity_score >= params_.pc_score_threshold && sc_result.matched_id >= 0)
    {
      candidate_ids.push_back(sc_result.matched_id);
      RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] PC candidate: id=%d score=%.3f",
                sc_result.matched_id, sc_result.pc_similarity_score);
    }
  }

  // Get candidates from ORB BoW (vision descriptor)
  if (loop_detector_)
  {
    // Extract ORB features from current image
    cv::Mat current_desc;
    std::vector<cv::KeyPoint> current_kpts;
    
    cv::Ptr<cv::ORB> orb = cv::ORB::create(1500);
    orb->detectAndCompute(current_image, cv::Mat(), current_kpts, current_desc);

    if (!current_desc.empty())
    {
      // Match with database: find top candidates by BoW score
      // For now, linear search through database

      struct VisionCandidate {
        int id;
        int matched_feature_count;
        float score;
      };

      std::vector<VisionCandidate> vision_candidates;

      for (const auto &record : keyframe_database_)
      {
        if (record.orb_descriptors.empty())
          continue;

        // Compute hamming distance matches
        cv::BFMatcher matcher(cv::NORM_HAMMING, true); // crossCheck = true
        std::vector<cv::DMatch> matches;
        matcher.match(current_desc, record.orb_descriptors, matches);

        if (matches.size() >= static_cast<size_t>(params_.pnp_min_matches / 2)) // Coarse threshold
        {
          float score = static_cast<float>(matches.size()) / current_desc.rows;
          if (score >= params_.bow_score_threshold)
          {
            vision_candidates.push_back({record.id, static_cast<int>(matches.size()), score});
          }
        }
      }

      // Sort by match count and take top-K
      std::sort(vision_candidates.begin(), vision_candidates.end(),
                [](const VisionCandidate &a, const VisionCandidate &b) {
                  return a.matched_feature_count > b.matched_feature_count;
                });

      for (int i = 0; i < std::min(static_cast<int>(vision_candidates.size()),
                                     params_.bow_top_candidates); ++i)
      {
        candidate_ids.push_back(vision_candidates[i].id);
        RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Vision candidate: id=%d matches=%d score=%.3f",
                  vision_candidates[i].id, vision_candidates[i].matched_feature_count,
                  vision_candidates[i].score);
      }
    }
  }

  // Remove duplicates while preserving order
  std::vector<int> unique_candidates;
  for (int id : candidate_ids)
  {
    if (std::find(unique_candidates.begin(), unique_candidates.end(), id) ==
        unique_candidates.end())
    {
      unique_candidates.push_back(id);
    }
  }

  return unique_candidates;
}

bool RelocationManager::refineLiDARLocalization(const PointCloudXYZIPtr &candidate_cloud,
                                                 const PointCloudXYZIPtr &current_cloud,
                                                 Eigen::Matrix3d &rotation,
                                                 Eigen::Vector3d &translation,
                                                 int &inlier_count,
                                                 float &fitness_score)
{
  if (!candidate_cloud || !current_cloud || candidate_cloud->empty() || current_cloud->empty())
    return false;

  // Downsample for faster ICP
  PointCloudXYZIPtr candidate_ds(new PointCloudXYZI());
  PointCloudXYZIPtr current_ds(new PointCloudXYZI());

  pcl::VoxelGrid<pcl::PointXYZI> voxel_filter;
  voxel_filter.setLeafSize(0.2f, 0.2f, 0.2f); // 20cm voxel size

  voxel_filter.setInputCloud(candidate_cloud);
  voxel_filter.filter(*candidate_ds);

  voxel_filter.setInputCloud(current_cloud);
  voxel_filter.filter(*current_ds);

  if (candidate_ds->size() < 10 || current_ds->size() < 10)
    return false;

  // Fast ICP
  pcl::IterativeClosestPoint<pcl::PointXYZI, pcl::PointXYZI> icp;
  icp.setInputSource(current_ds);  // Current (to be transformed)
  icp.setInputTarget(candidate_ds); // Candidate (reference)
  icp.setMaxCorrespondenceDistance(params_.icp_max_correspondence_dist);
  icp.setMaximumIterations(params_.icp_max_iterations);
  icp.setTransformationEpsilon(1e-6);
  icp.setEuclideanFitnessEpsilon(1e-6);

  PointCloudXYZI aligned;
  icp.align(aligned);

  if (!icp.hasConverged())
  {
    RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] ICP did not converge");
    return false;
  }

  fitness_score = icp.getFitnessScore();
  if (fitness_score > params_.icp_fitness_threshold)
  {
    RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] ICP fitness too high: %.3f > %.3f",
              fitness_score, params_.icp_fitness_threshold);
    return false;
  }

  // Extract rotation and translation from ICP transformation matrix
  Eigen::Matrix4f T = icp.getFinalTransformation();
  rotation = T.block<3, 3>(0, 0).cast<double>();
  translation = T.block<3, 1>(0, 3).cast<double>();

  // Count inliers (points with small residual)
  inlier_count = 0;
  for (size_t i = 0; i < current_ds->size(); ++i)
  {
    Eigen::Vector3f p = current_ds->points[i].getVector3fMap();
    Eigen::Vector3f p_transformed = (T.block<3, 3>(0, 0) * p) +
                                     T.block<3, 1>(0, 3).cast<float>();

    // Find nearest neighbor
    pcl::KdTreeFLANN<pcl::PointXYZI> kdtree;
    kdtree.setInputCloud(candidate_ds);
    std::vector<int> indices(1);
    std::vector<float> distances(1);

    pcl::PointXYZI p_query;
    p_query.x = p_transformed(0);
    p_query.y = p_transformed(1);
    p_query.z = p_transformed(2);

    if (kdtree.nearestKSearch(p_query, 1, indices, distances) > 0)
    {
      if (distances[0] < params_.icp_max_correspondence_dist *
                        params_.icp_max_correspondence_dist)
      {
        ++inlier_count;
      }
    }
  }

  return true;
}

bool RelocationManager::refineVisionLocalization(const KeyframeRecord &candidate,
                                                  const cv::Mat &current_image,
                                                  Eigen::Matrix3d &rotation,
                                                  Eigen::Vector3d &translation,
                                                  int &inlier_count)
{
  if (candidate.orb_descriptors.empty() || current_image.empty())
    return false;

  // Extract ORB features from current image
  cv::Mat current_desc;
  std::vector<cv::KeyPoint> current_kpts;

  cv::Ptr<cv::ORB> orb = cv::ORB::create(1500);
  orb->detectAndCompute(current_image, cv::Mat(), current_kpts, current_desc);

  if (current_desc.empty() || current_kpts.size() < 10)
  {
    RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Too few features in current image: %zu", current_kpts.size());
    return false;
  }

  // Match descriptors
  cv::BFMatcher matcher(cv::NORM_HAMMING, false); // crossCheck = false for more matches
  std::vector<std::vector<cv::DMatch>> knn_matches;
  matcher.knnMatch(candidate.orb_descriptors, current_desc, knn_matches, 2);

  // Lowe's ratio test
  std::vector<cv::DMatch> good_matches;
  for (const auto &match_pair : knn_matches)
  {
    if (match_pair.size() < 2)
      continue;

    float ratio = match_pair[0].distance / static_cast<float>(match_pair[1].distance);
    if (ratio < 0.7f) // Lowe's threshold
    {
      good_matches.push_back(match_pair[0]);
    }
  }

  if (good_matches.size() < static_cast<size_t>(params_.pnp_min_matches))
  {
    RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Not enough good matches: %zu < %d",
              good_matches.size(), params_.pnp_min_matches);
    return false;
  }

  // Build 3D-2D correspondence
  std::vector<cv::Point3f> object_points; // 3D points from candidate keyframe
  std::vector<cv::Point2f> image_points;  // 2D points from current image

  // Get camera intrinsics (assume pinhole camera; hardcoded here for simplicity)
  // TODO: Get from vio_manager or pass as parameter
  cv::Mat camera_matrix = (cv::Mat_<double>(3, 3) <<
    800, 0, 320,
    0, 800, 240,
    0, 0, 1);
  cv::Mat dist_coeffs = cv::Mat::zeros(5, 1, CV_64F);

  for (const auto &match : good_matches)
  {
    // 3D point from candidate keyframe
    int candidate_idx = match.trainIdx;
    if (candidate_idx < static_cast<int>(candidate.orb_keypoints.size()))
    {
      // Use 3D position estimated from 3D feature in candidate cloud
      // For now, use a default small offset (in real use, need 3D feature positions)
      object_points.push_back(cv::Point3f(0.1f, 0.1f, 1.0f));
    }

    // 2D point from current image
    int current_idx = match.queryIdx;
    if (current_idx < static_cast<int>(current_kpts.size()))
    {
      image_points.push_back(current_kpts[current_idx].pt);
    }
  }

  if (object_points.size() < static_cast<size_t>(params_.pnp_min_matches))
    return false;

  // PnP-RANSAC
  cv::Mat rvec, tvec;
  cv::Mat inlier_mask;

  bool pnp_success = cv::solvePnPRansac(
    object_points, image_points,
    camera_matrix, dist_coeffs,
    rvec, tvec,
    false, // useExtrinsicGuess
    params_.pnp_ransac_iterations,
    params_.pnp_reprojection_error,
    0.99, // confidence
    inlier_mask
  );

  if (!pnp_success)
  {
    RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] PnP-RANSAC failed");
    return false;
  }

  // Count inliers
  inlier_count = cv::countNonZero(inlier_mask);
  float inlier_ratio = inlier_count / static_cast<float>(object_points.size());

  if (inlier_ratio < params_.pnp_inlier_ratio_threshold)
  {
    RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] PnP inlier ratio too low: %.2f < %.2f",
              inlier_ratio, params_.pnp_inlier_ratio_threshold);
    return false;
  }

  // Convert rotation vector to rotation matrix
  cv::Mat rotation_cv;
  cv::Rodrigues(rvec, rotation_cv);
  rotation = Eigen::Map<Eigen::Matrix<double, 3, 3, Eigen::RowMajor>>(
    (double *)rotation_cv.data);

  // Convert translation
  translation(0) = tvec.at<double>(0, 0);
  translation(1) = tvec.at<double>(1, 0);
  translation(2) = tvec.at<double>(2, 0);

  return true;
}

bool RelocationManager::verifyAndFuseSensors(const Eigen::Matrix3d &rotation_vision,
                                              const Eigen::Vector3d &translation_vision,
                                              int vision_inliers,
                                              const Eigen::Matrix3d &rotation_lidar,
                                              const Eigen::Vector3d &translation_lidar,
                                              int lidar_inliers,
                                              Eigen::Matrix3d &fused_rotation,
                                              Eigen::Vector3d &fused_translation,
                                              float &fused_confidence)
{
  // Check consistency
  double rot_diff = rotationDifference(rotation_vision, rotation_lidar);
  double trans_diff = (translation_vision - translation_lidar).norm();

  bool consistent = (rot_diff < params_.rotation_consistency_threshold) &&
                    (trans_diff < params_.translation_consistency_threshold);

  if (!consistent)
  {
    RCLCPP_WARN(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Sensor estimates inconsistent: "
             "rot_diff=%.1f deg (thresh=%.1f), trans_diff=%.3f m (thresh=%.3f)",
             rot_diff, params_.rotation_consistency_threshold,
             trans_diff, params_.translation_consistency_threshold);

    // Use more reliable estimate (higher inlier count)
    if (vision_inliers > lidar_inliers)
    {
      fused_rotation = rotation_vision;
      fused_translation = translation_vision;
      fused_confidence = 0.6f; // Lower confidence for inconsistent estimates
    }
    else
    {
      fused_rotation = rotation_lidar;
      fused_translation = translation_lidar;
      fused_confidence = 0.6f;
    }

    return false; // Not reliable
  }

  // Sensors consistent: weighted fusion
  float total_weight = params_.vision_weight + params_.lidar_weight;
  float w_v = params_.vision_weight / total_weight;
  float w_l = params_.lidar_weight / total_weight;

  // For rotation: use SLERP (spherical linear interpolation)
  // Simplified: convert to quaternions, interpolate, convert back
  Eigen::Quaterniond q_vision(rotation_vision);
  Eigen::Quaterniond q_lidar(rotation_lidar);

  Eigen::Quaterniond q_fused = q_vision.slerp(w_l, q_lidar);
  fused_rotation = q_fused.toRotationMatrix();

  // For translation: linear interpolation
  fused_translation = w_v * translation_vision + w_l * translation_lidar;

  // Confidence: boosted if consistent
  float avg_inlier_ratio = (vision_inliers + lidar_inliers) / 200.0f; // Assume max 100 inliers each
  fused_confidence = std::min(1.0f, avg_inlier_ratio * 1.2f); // Boost for consistency

  RCLCPP_INFO(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Sensors consistent and fused: "
           "confidence=%.2f, vision_inliers=%d, lidar_inliers=%d",
           fused_confidence, vision_inliers, lidar_inliers);

  return true;
}

bool RelocationManager::relocalize(const cv::Mat &current_image,
                                    const PointCloudXYZIPtr &current_cloud_body,
                                    const Eigen::Quaterniond &last_valid_rotation,
                                    const Eigen::Vector3d &last_valid_translation,
                                    RelocationResult &result)
{
  result = RelocationResult();

  if (keyframe_database_.empty())
  {
    RCLCPP_WARN(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Relocalization database empty");
    return false;
  }

  // Stage 1: Get global candidates
  std::vector<int> candidate_ids = getGlobalCandidates(current_image, current_cloud_body);

  if (candidate_ids.empty())
  {
    RCLCPP_WARN(rclcpp::get_logger("RelocationManager"), "[RelocationManager] No global candidates found");
    return false;
  }

  RCLCPP_INFO(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Found %zu global candidates", candidate_ids.size());

  // Stage 2 & 3: Refine candidates and find best match
  Eigen::Matrix3d best_rotation = Eigen::Matrix3d::Identity();
  Eigen::Vector3d best_translation = Eigen::Vector3d::Zero();
  float best_confidence = 0.0f;
  int best_matched_id = -1;
  bool best_vision_valid = false;
  bool best_lidar_valid = false;

  for (int cand_id : candidate_ids)
  {
    // Find keyframe record
    const KeyframeRecord *candidate_record = nullptr;
    for (const auto &record : keyframe_database_)
    {
      if (record.id == cand_id)
      {
        candidate_record = &record;
        break;
      }
    }

    if (!candidate_record)
      continue;

    RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Processing candidate: id=%d", cand_id);

    // Refine LiDAR localization
    Eigen::Matrix3d rot_lidar;
    Eigen::Vector3d trans_lidar;
    int lidar_inliers = 0;
    float lidar_fitness = 1.0f;

    bool lidar_valid = refineLiDARLocalization(candidate_record->point_cloud,
                                                current_cloud_body,
                                                rot_lidar, trans_lidar,
                                                lidar_inliers, lidar_fitness);

    // Refine vision localization
    Eigen::Matrix3d rot_vision;
    Eigen::Vector3d trans_vision;
    int vision_inliers = 0;

    bool vision_valid = refineVisionLocalization(*candidate_record, current_image,
                                                  rot_vision, trans_vision, vision_inliers);

    // Verify and fuse
    Eigen::Matrix3d fused_rot;
    Eigen::Vector3d fused_trans;
    float confidence;

    if (lidar_valid && vision_valid)
    {
      verifyAndFuseSensors(rot_vision, trans_vision, vision_inliers,
                           rot_lidar, trans_lidar, lidar_inliers,
                           fused_rot, fused_trans, confidence);
    }
    else if (vision_valid)
    {
      fused_rot = rot_vision;
      fused_trans = trans_vision;
      confidence = 0.7f;
    }
    else if (lidar_valid)
    {
      fused_rot = rot_lidar;
      fused_trans = trans_lidar;
      confidence = 0.7f;
    }
    else
    {
      RCLCPP_DEBUG(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Candidate %d: both vision and lidar refinement failed", cand_id);
      continue;
    }

    // Track best candidate
    if (confidence > best_confidence)
    {
      best_confidence = confidence;
      best_rotation = fused_rot;
      best_translation = fused_trans;
      best_matched_id = cand_id;
      best_vision_valid = vision_valid;
      best_lidar_valid = lidar_valid;

      result.vision_score = vision_valid ? 1.0f - (float)vision_inliers / 100.0f : 0.0f;
      result.lidar_score = lidar_valid ? lidar_fitness : 1.0f;
      result.vision_inliers = vision_inliers;
      result.lidar_inliers = lidar_inliers;
    }
  }

  if (best_confidence > 0.5f && best_matched_id >= 0) // Threshold for success
  {
    result.success = true;
    result.matched_keyframe_id = best_matched_id;
    result.rotation_estimate = best_rotation;
    result.translation_estimate = best_translation;
    result.confidence = best_confidence;
    result.vision_valid = best_vision_valid;
    result.lidar_valid = best_lidar_valid;
    result.sensors_consistent = (best_vision_valid && best_lidar_valid);

    RCLCPP_WARN(rclcpp::get_logger("RelocationManager"), "[RelocationManager] RELOCALIZATION SUCCESS: matched_id=%d, "
             "confidence=%.2f, vision=%s, lidar=%s",
             best_matched_id, best_confidence,
             best_vision_valid ? "yes" : "no",
             best_lidar_valid ? "yes" : "no");

    consecutive_poor_tracking_frames_ = 0;
    return true;
  }

  RCLCPP_WARN(rclcpp::get_logger("RelocationManager"), "[RelocationManager] Relocalization failed: best_confidence=%.2f < threshold",
           best_confidence);
  return false;
}

void RelocationManager::reset()
{
  consecutive_poor_tracking_frames_ = 0;
  last_tracked_rotation_ = Eigen::Matrix3d::Identity();
  last_tracked_translation_ = Eigen::Vector3d::Zero();
}

Eigen::Matrix3d RelocationManager::quaternionToMatrix(const Eigen::Quaterniond &q)
{
  return q.toRotationMatrix();
}

double RelocationManager::rotationDifference(const Eigen::Matrix3d &R1,
                                              const Eigen::Matrix3d &R2)
{
  // Compute rotation difference in degrees
  // Use log map: ||log(R1.T * R2)||
  Eigen::Matrix3d dR = R1.transpose() * R2;
  Eigen::AngleAxisd aa(dR);
  return aa.angle() * 57.2957795; // Convert to degrees
}

