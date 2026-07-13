/**
 * PoseGraphOptimizerConfig.h
 *
 * Configuration structures for pose graph optimization
 * Designed to be read directly from ROS parameter server via LIVMapper::readParameters()
 */

#ifndef FAST_LIVO2_POSE_GRAPH_OPTIMIZER_CONFIG_H
#define FAST_LIVO2_POSE_GRAPH_OPTIMIZER_CONFIG_H

#include <string>
#include <Eigen/Core>

namespace ORB_SLAM3
{

// ============================================================================
// ORB Loop Detection Configuration
// ============================================================================
struct ORBLoopConfig
{
    bool en = false;
    std::string vocab_file = "";
    int nfeatures = 1500;
    double min_bow_score = 0.05;
    int min_match_count = 80;
    int min_inliers = 50;
    int min_kf_separation = 30;
    double ransac_reproj_th = 1.5;
};

// ============================================================================
// Scan Context++ Loop Detection Configuration
// ============================================================================
struct ScanContextLoopConfig
{
    bool en = true;
    int num_rings = 20;
    int num_sectors = 60;
    double max_range = 80.0;
    int num_candidates = 10;
    double pc_score_threshold = 0.5;
    int min_scan_separation = 30;
    int min_inliers_icp = 50;
    double icp_max_correspondence_dist = 0.5;
    int icp_max_iterations = 50;
};

// ============================================================================
// Loop Closure Configuration
// ============================================================================
struct LoopClosureConfig
{
    bool en = true;
    std::string backend = "scan_context";  // "orb" / "scan_context" / "both"

    ORBLoopConfig orb;
    ScanContextLoopConfig scan_context;

    double rotation_information_scale = 1.0;
    double translation_information_scale = 1.0;
    double outlier_threshold = 1.0;
    double rotation_weight = 1.0;
    double translation_weight = 1.0;
};

// ============================================================================
// GNSS Configuration
// ============================================================================
struct GNSSOptimizerConfig
{
    bool en = true;

    // Signal quality
    int min_signal_quality = 20;
    int min_satellites = 5;
    double max_dilution_of_precision = 10.0;

    // Constraints
    double information_scale = 1.0;
    double outlier_threshold = 3.0;
    bool use_covariance = true;
    bool quality_weighting = true;

    // Position update
    double min_position_update_distance = 0.1;
    double min_time_between_constraints = 1.0;

    // Outlier rejection
    bool enable_outlier_rejection = true;
    bool velocity_consistency_check = true;
    double max_position_jump = 10.0;
};

// ============================================================================
// Adjacent Odometry Chain Configuration
// ============================================================================
struct OdometryChainConfig
{
    bool en = false;
    double rotation_information_scale = 5.0;
    double translation_information_scale = 5.0;
};

// ============================================================================
// Incremental Optimization Configuration
// ============================================================================
struct IncrementalOptConfig
{
    bool en = true;
    bool only_optimize_recent = true;
    int recent_keyframe_window = 20;
};

// ============================================================================
// Solver Configuration
// ============================================================================
struct SolverConfig
{
    std::string type = "levenberg_marquardt";
    std::string linear_solver = "eigen";
    double max_solver_time = 5.0;
    double solver_tolerance = 1e-3;
};

// ============================================================================
// Relocalization Configuration
// ============================================================================
struct RelocationConfig
{
    bool en = true;

    // Loss detection parameters
    int min_tracked_features = 50;
    int loss_detection_frame_count = 3;
    double max_pose_velocity = 5.0;

    // Candidate retrieval parameters
    int pc_top_candidates = 5;
    int bow_top_candidates = 5;
    double pc_score_threshold = 0.4;

    // ICP parameters (for LiDAR)
    int icp_max_iterations = 20;
    double icp_fitness_threshold = 0.5;

    // PnP parameters (for vision)
    int pnp_min_matches = 20;
    double pnp_inlier_ratio_threshold = 0.3;

    // Fusion parameters
    double vision_weight = 0.5;
    double lidar_weight = 0.5;
    double rotation_consistency_threshold = 10.0;
    double translation_consistency_threshold = 0.5;
};

// ============================================================================
// Main Pose Graph Optimizer Configuration
// ============================================================================
struct PoseGraphOptimizerConfig
{
    bool en = true;
    bool verbose = true;
    int max_iterations = 10;
    int min_constraints_to_optimize = 1;
    bool use_robust_kernels = true;

    LoopClosureConfig loop_closure;
    GNSSOptimizerConfig gnss;
    OdometryChainConfig odometry;
    IncrementalOptConfig incremental;
    SolverConfig solver;
    RelocationConfig relocation;
};

}  // namespace ORB_SLAM3

#endif  // FAST_LIVO2_POSE_GRAPH_OPTIMIZER_CONFIG_H
