/**
 * File: scan_context_plusplus.h
 * 
 * Scan Context++ implementation for LiDAR-based loop closure detection.
 * 
 * Key design:
 * - Polar Context (PC) descriptor: robust to rotation, used for candidate retrieval
 * - Cart Context (CC) descriptor: encodes translation, used for translation estimation
 * 
 * Workflow:
 * 1. Extract PC and CC from current LiDAR frame
 * 2. Find candidates using PC similarity (via KNN/search)
 * 3. When PC match found: estimate rotation Rcq from PC
 * 4. Rotate current frame point cloud using Rcq
 * 5. Recompute CC for rotated frame
 * 6. Match recomputed CC with candidate's CC to get translation tcq
 * 7. Output relative pose (Rcq, tcq)
 */

#ifndef FAST_LIVO_SCAN_CONTEXT_PLUSPLUS_H_
#define FAST_LIVO_SCAN_CONTEXT_PLUSPLUS_H_

#include <opencv2/core.hpp>
#include <Eigen/Core>
#include <pcl/point_cloud.h>
#include <pcl/point_types.h>

#include <vector>
#include <deque>
#include <memory>
#include <string>

// Type aliases for point clouds used in FAST-LIVO2
typedef pcl::PointCloud<pcl::PointXYZI> PointCloudXYZI;
typedef PointCloudXYZI::Ptr PointCloudXYZIPtr;

struct ScanContextParams
{
  // Ring and sector configuration
  int num_rings = 20;        // Number of rings in cylindrical coordinates
  int num_sectors = 60;      // Number of sectors in cylindrical coordinates
  float max_range = 80.0f;   // Maximum range for descriptor extraction (meters)
  
  // Descriptor smoothing (for robustness)
  int pc_smooth_kernel_size = 1;  // Gaussian kernel size for PC smoothing 
  int cc_smooth_kernel_size = 1;  // Gaussian kernel size for CC smoothing
  
  // Candidate search & consistency
  int num_candidates = 10;              // Number of top candidates to retrieve
  int min_pc_similarity_score = 0.5f;   // Minimum normalized PC distance
  float pc_score_threshold = 0.6f;      // PC score for accepting candidate
  
  // Geometric verification (for rotation and translation)
  int min_inliers_icp = 100;            // Minimum inlier count for ICP/point matching
  double icp_max_correspondence_dist = 1.0;  // Maximum correspondence distance for point matching
  
  // Database management
  int max_scans = 2000;                 // Maximum number of scans in database
  int min_scan_separation = 30;         // Do not match against the most recent N scans
  
  // Debug/saving
  bool save_descriptors = false;        // Save PC/CC descriptors to files for debugging
  std::string descriptor_output_dir = "/tmp/scan_context_debug";
};

// Polar Context descriptor (global descriptor, rotation-invariant)
struct PolarContextDescriptor
{
  cv::Mat mat;  // M x N matrix (num_rings x num_sectors)
  
  // Fast serialization for similarity computation
  std::vector<float> flattened;  // Flattened vector for quick distance computation
  
  PolarContextDescriptor() : mat(), flattened() {}
  
  explicit PolarContextDescriptor(const cv::Mat &m) : mat(m)
  {
    if (!m.empty())
    {
      flattened.assign(m.ptr<float>(0), m.ptr<float>(0) + m.total());
    }
  }
};

// Cart Context descriptor (encodes translation information)
struct CartContextDescriptor
{
  cv::Mat mat;  // M x N matrix (num_rings x num_sectors)
  
  std::vector<float> flattened;
  
  CartContextDescriptor() : mat(), flattened() {}
  
  explicit CartContextDescriptor(const cv::Mat &m) : mat(m)
  {
    if (!m.empty())
    {
      flattened.assign(m.ptr<float>(0), m.ptr<float>(0) + m.total());
    }
  }
};

// Single LiDAR scan entry in the database
struct LiDARScanEntry
{
  int id = -1;
  double timestamp = 0.0;
  
  PointCloudXYZIPtr cloud;  // Original point cloud
  
  PolarContextDescriptor pc_descriptor;
  CartContextDescriptor cc_descriptor;
};

// Loop detection result for Scan Context matching
struct ScanContextLoopResult
{
  bool detected = false;
  
  int current_id = -1;
  int matched_id = -1;
  
  // Rotation estimation from PC
  Eigen::Matrix3d rotation_estimate;  // Rcq: rotation from candidate frame to current frame
  
  // Translation estimation from CC
  Eigen::Vector3d translation_estimate;  // tcq: translation from candidate to current
  
  // Matching quality metrics
  float pc_similarity_score = 0.0f;  // PC distance (lower = better match)
  float cc_similarity_score = 0.0f;  // CC distance after rotation correction
  int pc_matched_sector = -1;        // Matched sector for rotation calculation
  
  // Inlier count from point-to-point matching (ICP-like verification)
  int inlier_count = 0;
};

/**
 * Scan Context++ detector for LiDAR-based loop closure detection.
 * 
 * Key algorithm:
 * 1. PC-based candidate retrieval (rotation-robust)
 * 2. Rotation estimation from best PC match
 * 3. Point cloud rotation and CC recomputation
 * 4. Translation extraction from CC similarity
 * 5. Final verification via point cloud alignment
 */
class ScanContextPlusPlus
{
public:
  explicit ScanContextPlusPlus(const ScanContextParams &params = ScanContextParams());
  
  ~ScanContextPlusPlus() = default;
  
  void reset();
  
  /**
   * Add a new LiDAR scan to the database and run loop detection.
   * 
   * @param cloud Input point cloud (PCL format, PointXYZI)
   * @param timestamp Timestamp of the scan
   * @param result Output loop detection result
   * @return true if loop candidate found and rotation/translation estimated
   */
  bool addScanAndDetect(const PointCloudXYZIPtr &cloud, double timestamp, ScanContextLoopResult &result);
  
  int scanCount() const;
  
  bool isDatabaseEmpty() const;

private:
  
  // Descriptor computation
  void extractPolarContext(const PointCloudXYZIPtr &cloud, PolarContextDescriptor &pc);
  void extractCartContext(const PointCloudXYZIPtr &cloud, CartContextDescriptor &cc);
  
  /**
   * Project point cloud to ring-sector grid.
   * @param cloud Input point cloud
   * @param rings Output ring indices for each point
   * @param sectors Output sector indices for each point
   * @return Grid of heights (max or mean) for each cell
   */
  cv::Mat projectToGrid(const PointCloudXYZIPtr &cloud, 
                        std::vector<int> &rings, std::vector<int> &sectors);
  
  // Descriptor distance computation
  float computePCDistance(const PolarContextDescriptor &pc1, 
                          const PolarContextDescriptor &pc2,
                          int &best_shift) const;
  
  float computeCCDistance(const CartContextDescriptor &cc1,
                          const CartContextDescriptor &cc2) const;
  
  // Rotation estimation from PC shift
  Eigen::Matrix3d estimateRotationFromPCShift(int shift_sectors, 
                                              const PointCloudXYZIPtr &cloud);
  
  // Point cloud rotation
  PointCloudXYZIPtr rotatePointCloud(const PointCloudXYZIPtr &cloud,
                                     const Eigen::Matrix3d &rotation);
  
  // Translation extraction from CC (simplified: using grid centroid shift)
  Eigen::Vector3d estimateTranslationFromCC(const CartContextDescriptor &cc_current,
                                            const CartContextDescriptor &cc_candidate);
  
  // Point cloud alignment verification (ICP-like)
  int verifyAlignment(const PointCloudXYZIPtr &cloud_current,
                      const PointCloudXYZIPtr &cloud_candidate,
                      const Eigen::Matrix3d &rotation,
                      const Eigen::Vector3d &translation);
  
private:
  ScanContextParams params_;
  
  int next_scan_id_ = 0;
  std::vector<LiDARScanEntry> database_;
  
  // For temporal consistency (similar to LoopDetector)
  std::deque<int> recent_best_ids_;
  int last_accepted_loop_id_ = -1;
};

#endif  // FAST_LIVO_SCAN_CONTEXT_PLUSPLUS_H_

