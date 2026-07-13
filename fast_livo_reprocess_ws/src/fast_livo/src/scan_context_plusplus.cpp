/**
 * File: scan_context_plusplus.cpp
 * 
 * Scan Context++ implementation for LiDAR loop closure detection.
 */

#include "scan_context_plusplus.h"

#include <rclcpp/rclcpp.hpp>
#include <opencv2/imgproc.hpp>
#include <cmath>
#include <algorithm>
#include <iostream>
#include <limits>
#include <Eigen/Geometry>
#include <pcl/common/distances.h>
#include <pcl/kdtree/kdtree_flann.h>

namespace {
  // Helper to check NaN/Inf
  inline bool is_valid(float v) {
    return std::isfinite(v);
  }
} // namespace

ScanContextPlusPlus::ScanContextPlusPlus(const ScanContextParams &params) 
  : params_(params) 
{
  RCLCPP_INFO(rclcpp::get_logger("ScanContextPlusPlus"), "[ScanContextPlusPlus] Initialized with: rings=%d, sectors=%d, max_range=%.1f m",
           params_.num_rings, params_.num_sectors, params_.max_range);
}

void ScanContextPlusPlus::reset()
{
  database_.clear();
  recent_best_ids_.clear();
  next_scan_id_ = 0;
  last_accepted_loop_id_ = -1;
}

int ScanContextPlusPlus::scanCount() const
{
  return static_cast<int>(database_.size());
}

bool ScanContextPlusPlus::isDatabaseEmpty() const
{
  return database_.empty();
}

cv::Mat ScanContextPlusPlus::projectToGrid(const PointCloudXYZIPtr &cloud,
                                           std::vector<int> &rings,
                                           std::vector<int> &sectors)
{
  rings.assign(cloud->size(), -1);
  sectors.assign(cloud->size(), -1);
  
  cv::Mat grid(params_.num_rings, params_.num_sectors, CV_32F, cv::Scalar(0.0f));
  
  for (size_t i = 0; i < cloud->size(); ++i)
  {
    const auto &pt = cloud->points[i];
    float x = pt.x, y = pt.y, z = pt.z;
    float range = std::sqrt(x*x + y*y + z*z);
    
    if (range < 0.1f || range > params_.max_range) continue;
    
    // Ring index: based on elevation angle
    // Assuming typical LiDAR: z is vertical, range is in xy plane
    float xy = std::sqrt(x*x + y*y);
    float angle = std::atan2(z, xy);  // elevation angle in [-pi/2, pi/2]
    
    // Map elevation angle to ring: [-pi/2, pi/2] -> [0, num_rings-1]
    int ring_idx = static_cast<int>(
      (angle + M_PI/2.0f) / M_PI * (params_.num_rings - 1)
    );
    ring_idx = std::max(0, std::min(ring_idx, params_.num_rings - 1));
    
    // Sector index: based on azimuth angle
    float azimuth = std::atan2(y, x);  // [-pi, pi]
    int sector_idx = static_cast<int>(
      (azimuth + M_PI) / (2.0f * M_PI) * params_.num_sectors
    ) % params_.num_sectors;
    sector_idx = std::max(0, std::min(sector_idx, params_.num_sectors - 1));
    
    rings[i] = ring_idx;
    sectors[i] = sector_idx;
    
    // Store max range in grid cell (or could use mean)
    float &cell = grid.at<float>(ring_idx, sector_idx);
    cell = std::max(cell, range);
  }
  
  return grid;
}

void ScanContextPlusPlus::extractPolarContext(const PointCloudXYZIPtr &cloud,
                                              PolarContextDescriptor &pc)
{
  std::vector<int> rings, sectors;
  cv::Mat grid = projectToGrid(cloud, rings, sectors);
  
  // Normalize to [0, 1]
  double min_val, max_val;
  cv::minMaxLoc(grid, &min_val, &max_val);
  if (max_val > 1e-6)
  {
    grid = (grid - min_val) / (max_val - min_val + 1e-6);
  }
  
  // Smooth if needed
  if (params_.pc_smooth_kernel_size > 1)
  {
    cv::GaussianBlur(grid, grid, 
                     cv::Size(params_.pc_smooth_kernel_size, params_.pc_smooth_kernel_size),
                     0);
  }
  
  pc.mat = grid.clone();
  pc.flattened.assign(grid.ptr<float>(0), grid.ptr<float>(0) + grid.total());
}

void ScanContextPlusPlus::extractCartContext(const PointCloudXYZIPtr &cloud,
                                             CartContextDescriptor &cc)
{
  // Cart Context: horizontal (xy) projection 
  // Encode horizontal distance and density
  
  cv::Mat grid(params_.num_rings, params_.num_sectors, CV_32F, cv::Scalar(0.0f));
  cv::Mat count(params_.num_rings, params_.num_sectors, CV_32F, cv::Scalar(0.0f));
  
  for (const auto &pt : cloud->points)
  {
    float x = pt.x, y = pt.y, z = pt.z;
    float xy_range = std::sqrt(x*x + y*y);  // Horizontal distance
    
    if (xy_range < 0.1f || xy_range > params_.max_range) continue;
    
    // Ring: still based on elevation
    float angle = std::atan2(z, xy_range);
    int ring_idx = static_cast<int>(
      (angle + M_PI/2.0f) / M_PI * (params_.num_rings - 1)
    );
    ring_idx = std::max(0, std::min(ring_idx, params_.num_rings - 1));
    
    // Sector: azimuth as before
    float azimuth = std::atan2(y, x);
    int sector_idx = static_cast<int>(
      (azimuth + M_PI) / (2.0f * M_PI) * params_.num_sectors
    ) % params_.num_sectors;
    sector_idx = std::max(0, std::min(sector_idx, params_.num_sectors - 1));
    
    // Accumulate horizontal range (for translation estimation)
    grid.at<float>(ring_idx, sector_idx) += xy_range;
    count.at<float>(ring_idx, sector_idx) += 1.0f;
  }
  
  // Average
  for (int i = 0; i < grid.rows; ++i)
  {
    for (int j = 0; j < grid.cols; ++j)
    {
      if (count.at<float>(i, j) > 0.5f)
      {
        grid.at<float>(i, j) /= count.at<float>(i, j);
      }
    }
  }
  
  // Normalize
  double min_val, max_val;
  cv::minMaxLoc(grid, &min_val, &max_val);
  if (max_val > 1e-6)
  {
    grid = (grid - min_val) / (max_val - min_val + 1e-6);
  }
  
  // Smooth
  if (params_.cc_smooth_kernel_size > 1)
  {
    cv::GaussianBlur(grid, grid,
                     cv::Size(params_.cc_smooth_kernel_size, params_.cc_smooth_kernel_size),
                     0);
  }
  
  cc.mat = grid.clone();
  cc.flattened.assign(grid.ptr<float>(0), grid.ptr<float>(0) + grid.total());
}

float ScanContextPlusPlus::computePCDistance(const PolarContextDescriptor &pc1,
                                             const PolarContextDescriptor &pc2,
                                             int &best_shift) const
{
  best_shift = 0;
  
  if (pc1.flattened.empty() || pc2.flattened.empty())
    return std::numeric_limits<float>::max();
  
  float best_dist = std::numeric_limits<float>::max();
  
  // Try different sector shifts (rotation alignment)
  for (int shift = 0; shift < params_.num_sectors; ++shift)
  {
    float dist = 0.0f;
    int count = 0;
    
    for (int ring = 0; ring < params_.num_rings; ++ring)
    {
      for (int sector = 0; sector < params_.num_sectors; ++sector)
      {
        int shifted_sector = (sector + shift) % params_.num_sectors;
        
        int idx1 = ring * params_.num_sectors + sector;
        int idx2 = ring * params_.num_sectors + shifted_sector;
        
        if (idx1 < static_cast<int>(pc1.flattened.size()) &&
            idx2 < static_cast<int>(pc2.flattened.size()))
        {
          float diff = pc1.flattened[idx1] - pc2.flattened[idx2];
          dist += diff * diff;
          ++count;
        }
      }
    }
    
    if (count > 0)
    {
      dist = std::sqrt(dist / count);
      if (dist < best_dist)
      {
        best_dist = dist;
        best_shift = shift;
      }
    }
  }
  
  return best_dist;
}

float ScanContextPlusPlus::computeCCDistance(const CartContextDescriptor &cc1,
                                             const CartContextDescriptor &cc2) const
{
  if (cc1.flattened.empty() || cc2.flattened.empty())
    return std::numeric_limits<float>::max();
  
  float dist = 0.0f;
  for (size_t i = 0; i < cc1.flattened.size() && i < cc2.flattened.size(); ++i)
  {
    float diff = cc1.flattened[i] - cc2.flattened[i];
    dist += diff * diff;
  }
  
  int n = std::min(cc1.flattened.size(), cc2.flattened.size());
  if (n > 0)
    dist = std::sqrt(dist / n);
  
  return dist;
}

Eigen::Matrix3d ScanContextPlusPlus::estimateRotationFromPCShift(int shift_sectors,
                                                                 const PointCloudXYZIPtr &cloud)
{
  // Shift in sectors corresponds to rotation around z-axis (yaw)
  // shift_sectors in [0, num_sectors-1] represents rotation angle
  double angle_rad = (shift_sectors / static_cast<double>(params_.num_sectors)) * 2.0 * M_PI;
  
  // Create rotation matrix around z-axis
  Eigen::Matrix3d R = Eigen::AngleAxisd(angle_rad, Eigen::Vector3d::UnitZ()).toRotationMatrix();
  
  return R;
}

PointCloudXYZIPtr ScanContextPlusPlus::rotatePointCloud(const PointCloudXYZIPtr &cloud,
                                                        const Eigen::Matrix3d &rotation)
{
  PointCloudXYZIPtr rotated(new PointCloudXYZI());
  rotated->reserve(cloud->size());
  
  Eigen::Matrix3f Rf = rotation.cast<float>();
  
  for (const auto &pt : cloud->points)
  {
    Eigen::Vector3f p(pt.x, pt.y, pt.z);
    Eigen::Vector3f p_rot = Rf * p;
    
    pcl::PointXYZI pt_rot;
    pt_rot.x = p_rot(0);
    pt_rot.y = p_rot(1);
    pt_rot.z = p_rot(2);
    pt_rot.intensity = pt.intensity;
    
    rotated->push_back(pt_rot);
  }
  
  rotated->width = rotated->size();
  rotated->height = 1;
  rotated->is_dense = true;
  
  return rotated;
}

Eigen::Vector3d ScanContextPlusPlus::estimateTranslationFromCC(const CartContextDescriptor &cc_current,
                                                               const CartContextDescriptor &cc_candidate)
{
  // Simple estimation: extract shift from CC grids
  // This is a simplified version; full Scan Context++ uses Chamfer matching
  
  // For now, return zero (translation should be further refined with ICP)
  // In a full implementation, you'd compute peak shift in CC
  return Eigen::Vector3d::Zero();
}

int ScanContextPlusPlus::verifyAlignment(const PointCloudXYZIPtr &cloud_current,
                                         const PointCloudXYZIPtr &cloud_candidate,
                                         const Eigen::Matrix3d &rotation,
                                         const Eigen::Vector3d &translation)
{
  // Simple point-to-point matching (ICP-like verification)
  
  if (!cloud_current || !cloud_candidate || cloud_current->empty() || cloud_candidate->empty())
    return 0;
  
  // Build KD-tree for candidate cloud
  pcl::KdTreeFLANN<pcl::PointXYZI> kdtree;
  kdtree.setInputCloud(cloud_candidate);
  
  int inlier_count = 0;
  Eigen::Matrix3f Rf = rotation.cast<float>();
  Eigen::Vector3f tf = translation.cast<float>();
  
  for (const auto &pt : cloud_current->points)
  {
    // Transform point
    Eigen::Vector3f p(pt.x, pt.y, pt.z);
    Eigen::Vector3f p_transformed = Rf * p + tf;
    
    pcl::PointXYZI p_query;
    p_query.x = p_transformed(0);
    p_query.y = p_transformed(1);
    p_query.z = p_transformed(2);
    
    // Find nearest neighbor
    std::vector<int> indices(1);
    std::vector<float> distances(1);
    
    if (kdtree.nearestKSearch(p_query, 1, indices, distances) > 0)
    {
      if (distances[0] < params_.icp_max_correspondence_dist * params_.icp_max_correspondence_dist)
      {
        ++inlier_count;
      }
    }
  }
  
  return inlier_count;
}

bool ScanContextPlusPlus::addScanAndDetect(const PointCloudXYZIPtr &cloud,
                                           double timestamp,
                                           ScanContextLoopResult &result)
{
  result = ScanContextLoopResult();
  
  if (!cloud || cloud->empty())
    return false;
  
  // Extract descriptors for current scan
  PolarContextDescriptor pc_current;
  CartContextDescriptor cc_current;
  
  extractPolarContext(cloud, pc_current);
  extractCartContext(cloud, cc_current);
  
  result.current_id = next_scan_id_;
  
  // Query database (PC-based candidate retrieval)
  int n_db = static_cast<int>(database_.size());
  int max_idx = std::max(0, n_db - params_.min_scan_separation);
  
  struct PCCandidate {
    int idx;
    int id;
    float score;
    int shift;
  };
  
  std::vector<PCCandidate> candidates;
  candidates.reserve(max_idx);
  
  // Find candidates using PC distance
  for (int i = 0; i < max_idx; ++i)
  {
    const auto &entry = database_[i];
    int shift = 0;
    float dist = computePCDistance(pc_current, entry.pc_descriptor, shift);
    
    // Normalize distance to [0, 1]
    float score = std::exp(-dist * dist);
    
    if (score >= params_.pc_score_threshold)
    {
      candidates.push_back({i, entry.id, score, shift});
    }
  }
  
  // Sort by score
  std::sort(candidates.begin(), candidates.end(),
            [](const PCCandidate &a, const PCCandidate &b) { return a.score > b.score; });
  
  // Take top candidates
  int n_candidates = std::min(static_cast<int>(candidates.size()), params_.num_candidates);
  
  int best_id = -1;
  float best_pc_score = 0.0f;
  float best_cc_score = std::numeric_limits<float>::max();
  Eigen::Matrix3d best_rotation = Eigen::Matrix3d::Identity();
  Eigen::Vector3d best_translation = Eigen::Vector3d::Zero();
  int best_inliers = 0;
  
  for (int j = 0; j < n_candidates; ++j)
  {
    const auto &cand = candidates[j];
    
    // Estimate rotation from PC shift
    Eigen::Matrix3d rotation = estimateRotationFromPCShift(cand.shift, cloud);
    
    // Rotate current cloud
    PointCloudXYZIPtr rotated_cloud = rotatePointCloud(cloud, rotation);
    
    // Recompute CC for rotated frame
    CartContextDescriptor cc_rotated;
    extractCartContext(rotated_cloud, cc_rotated);
    
    // Compute CC distance
    float cc_dist = computeCCDistance(cc_rotated, database_[cand.idx].cc_descriptor);
    
    // Estimate translation
    Eigen::Vector3d translation = estimateTranslationFromCC(cc_rotated, database_[cand.idx].cc_descriptor);
    
    // Verify alignment with point cloud matching
    int inliers = verifyAlignment(cloud, database_[cand.idx].cloud, rotation, translation);
    
    // Select best candidate based on combined score
    if (inliers >= params_.min_inliers_icp)
    {
      if (cc_dist < best_cc_score)
      {
        best_cc_score = cc_dist;
        best_id = cand.id;
        best_pc_score = cand.score;
        best_rotation = rotation;
        best_translation = translation;
        best_inliers = inliers;
      }
    }
  }
  
  // Add current scan to database
  LiDARScanEntry entry;
  entry.id = next_scan_id_;
  entry.timestamp = timestamp;
  entry.cloud = cloud;
  entry.pc_descriptor = pc_current;
  entry.cc_descriptor = cc_current;
  
  database_.push_back(entry);
  ++next_scan_id_;
  
  // Manage database size
  if (params_.max_scans > 0 && static_cast<int>(database_.size()) > params_.max_scans)
  {
    int overflow = database_.size() - params_.max_scans;
    database_.erase(database_.begin(), database_.begin() + overflow);
  }
  
  // Check temporal consistency (like LoopDetector)
  if (best_id >= 0)
  {
    recent_best_ids_.push_back(best_id);
    while (static_cast<int>(recent_best_ids_.size()) > 3)  // temporal window
      recent_best_ids_.pop_front();
    
    int hits = 0;
    for (int id : recent_best_ids_) if (id == best_id) ++hits;
    
    bool ok_temporal = (hits >= 2);
    bool not_repeated = (best_id != last_accepted_loop_id_);
    
    if (ok_temporal && not_repeated)
    {
      result.detected = true;
      result.matched_id = best_id;
      result.rotation_estimate = best_rotation;
      result.translation_estimate = best_translation;
      result.pc_similarity_score = best_pc_score;
      result.cc_similarity_score = best_cc_score;
      result.inlier_count = best_inliers;
      last_accepted_loop_id_ = best_id;
      
      return true;
    }
    else
    {
      // Report candidate without confirming as loop
      result.detected = false;
      result.matched_id = best_id;
      result.rotation_estimate = best_rotation;
      result.translation_estimate = best_translation;
      result.pc_similarity_score = best_pc_score;
      result.cc_similarity_score = best_cc_score;
      result.inlier_count = best_inliers;
    }
  }
  
  return false;
}

