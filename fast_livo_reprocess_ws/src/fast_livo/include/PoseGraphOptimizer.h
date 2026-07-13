/**
 * PoseGraphOptimizer.h
 * 
 * Joint pose-graph optimization for FAST-LIVO2
 * 
 * Integrates two constraint types for unified keyframe pose optimization:
 * - GNSS absolute position constraints (from GPS/RTK)
 * - Loop closure constraints (from ORB or Scan Context methods)
 * 
 * This is the primary interface for pose optimization in the system.
 * All constraints are solved jointly in a single optimization problem.
 * 
 * Typical usage flow:
 * 1. Create optimizer with configuration
 * 2. Add constraints via addGNSSConstraint/addLoopConstraint
 * 3. Call optimize() or optimizeIncremental()
 * 4. Extract optimized keyframe poses
 * 
 * Example:
 * \code
 * PoseGraphOptimizer::Config cfg;
 * cfg.verbose = true;
 * PoseGraphOptimizer optimizer(cfg);
 * 
 * optimizer.addGNSSConstraint(kf1->mnId, gnss_pos, gnss_cov);
 * optimizer.addLoopConstraint(kf_from->mnId, kf_to->mnId, relative_pose);
 * 
 * optimizer.optimize(all_keyframes);
 * \endcode
 */

#ifndef POSE_GRAPH_OPTIMIZER_H
#define POSE_GRAPH_OPTIMIZER_H

#include "G2oTypes_Core.h"
#include "BasicEdges.h"
#include "LoopClosureOptimizer.h"
#include "GNSSOptimizer.h"

#include <g2o/core/sparse_optimizer.h>
#include <g2o/core/block_solver.h>
#include <g2o/core/optimization_algorithm_levenberg.h>
#include <g2o/solvers/eigen/linear_solver_eigen.h>
#include <g2o/types/sba/types_six_dof_expmap.h>

#include <vector>
#include <map>
#include <memory>
#include <set>
#include <Eigen/Core>

namespace ORB_SLAM3
{

class KeyFrame;
class MapPoint;

/**
 * @class PoseGraphOptimizer
 * @brief Joint optimization of keyframe poses with multiple constraint types
 *
 * This optimizer combines:
 * - **GNSS Constraints**: Absolute position measurements from GPS/RTK
 * - **Loop Closure Constraints**: Pose relationships from place recognition
 *
 * Architecture:
 * - Maintains internal instances of GNSSOptimizer, LoopClosureOptimizer
 * - Delegates constraint addition to respective optimizers
 * - Creates unified g2o graph and optimizes all constraints jointly
 * - Supports both full and incremental optimization modes
 *
 * Features:
 * - Robust optimization with configurable kernels
 * - Incremental optimization for online systems
 * - Detailed diagnostic output
 * - Pose propagation to map points
 */
class PoseGraphOptimizer
{
public:
    /**
     * @struct Config
     * @brief Configuration for joint pose-graph optimization
     */
    struct Config
    {
        // General optimization
        int max_iterations = 20;            ///< Maximum iterations per optimization
        int min_iterations = 5;             ///< Minimum iterations
        bool verbose = false;               ///< Print detailed information
        bool timing_log_en = true;           ///< Print optimization timing information
        bool use_robust_kernels = true;     ///< Use robust estimation for outlier rejection

        // GNSS optimization config
        float gnss_information_scale = 100.0f;
        float gnss_outlier_threshold = 2.0f;

        // Loop closure optimization config
        float loop_rotation_scale = 1000.0f;
        float loop_translation_scale = 100.0f;
        float loop_huber_threshold = 1.0f;

        // Adjacent keyframe odometry chain config
        bool add_odometry_edges = false;
        float odom_rotation_scale = 5.0f;
        float odom_translation_scale = 5.0f;

        // Optimization strategy
        int min_constraints_to_optimize = 1;  ///< Minimum edges needed before optimizing
        int incremental_keyframe_window = 20; ///< Neighbor keyframes on each side
    };

public:
    PoseGraphOptimizer();

    /**
     * @brief Constructor
     * @param config Configuration parameters
     */
    explicit PoseGraphOptimizer(const Config& config);

    /**
     * @brief Destructor
     */
    ~PoseGraphOptimizer();

    // =====================================================================
    // Constraint Addition Interface
    // =====================================================================

    /**
     * @brief Add GNSS position constraint
     * @param keyframe_id Keyframe identifier
     * @param position GNSS position in world frame
     * @param covariance Position uncertainty (3x3 matrix)
     * @param signal_quality Signal quality 0-100
     * @return True if constraint added successfully
     */
    bool addGNSSConstraint(long unsigned int keyframe_id, const Eigen::Vector3d& position,
                          const Eigen::Matrix3d& covariance = Eigen::Matrix3d::Identity(),
                          int signal_quality = 100);

    /**
     * @brief Add multiple GNSS constraints
     * @param constraints Vector of GNSS constraints
     * @return Number of constraints added
     */
    int addGNSSConstraints(const std::vector<GNSSConstraint>& constraints);

    /**
     * @brief Add loop closure constraint
     * @param constraint The loop closure constraint
     * @return True if constraint added successfully
     */
    bool addLoopConstraint(const LoopClosureConstraint& constraint);

    /**
     * @brief Add multiple loop closure constraints
     * @param constraints Vector of loop constraints
     * @return Number of constraints added
     */
    int addLoopConstraints(const std::vector<LoopClosureConstraint>& constraints);

    // =====================================================================
    // Optimization Interface
    // =====================================================================

    /**
     * @brief Optimize all keyframe poses with current constraints
     *
     * Creates a unified g2o graph with:
     * - All pending IMU edges
     * - All pending GNSS edges
     * - All pending loop closure edges
     *
     * Then optimizes jointly and updates keyframe poses.
     *
     * @param keyframes All keyframes to optimize (modified in-place)
     * @param mappoints Optional: map points for consistency update
     * @return Number of iterations completed (0 if failed)
     */
    int optimize(std::vector<KeyFrame*>& keyframes,
                const std::vector<MapPoint*>* mappoints = nullptr);

    /**
     * @brief Incremental optimization
     * 
     * Optimizes only keyframes affected by newly added constraints.
     * More efficient than full optimization for online systems.
     * 
     * @param keyframes All keyframes
     * @param recently_added_ids IDs of keyframes with recent constraints
     * @param mappoints Optional: map points for update
     * @return Number of iterations
     */
    int optimizeIncremental(std::vector<KeyFrame*>& keyframes,
                           const std::vector<long unsigned int>& recently_added_ids,
                           const std::vector<MapPoint*>* mappoints = nullptr);

    /**
     * @brief Clear all pending constraints
     */
    void clearConstraints();

    // =====================================================================
    // Query Interface
    // =====================================================================

    /**
     * @brief Get total number of pending constraints
     */
    size_t constraintCount() const;

    /**
     * @brief Get number of pending GNSS constraints
     */
    size_t gnssConstraintCount() const;

    /**
     * @brief Get number of pending loop closure constraints
     */
    size_t loopConstraintCount() const;

    /**
     * @brief Get chi-square error from last optimization
     */
    double getLastError() const { return last_error_; }

    /**
     * @brief Get number of edges actually used in last optimization
     */
    size_t getLastEdgeCount() const { return last_edge_count_; }

    /**
     * @brief Set verbosity level
     */
    void setVerbose(bool verbose) { config_.verbose = verbose; }

private:
    /**
     * @brief Build and optimize a pose graph over the provided keyframes
     */
    int optimizeKeyframeSet(std::vector<KeyFrame*>& keyframes,
                            const std::set<long unsigned int>& fixed_keyframe_ids,
                            const std::vector<MapPoint*>* mappoints = nullptr);

    /**
     * @brief Internal method to perform unified optimization
     */
    int performOptimization(g2o::SparseOptimizer& optimizer,
                           const std::vector<KeyFrame*>& keyframes);

    /**
     * @brief Add adjacent keyframe odometry edges from the current fused poses
     */
    int addOdometryEdges(g2o::SparseOptimizer& optimizer,
                         const std::vector<KeyFrame*>& keyframes);

    /**
     * @brief Create information matrix for adjacent odometry constraints
     */
    Eigen::Matrix<double, 6, 6> createOdometryInformation() const;

    /**
     * @brief Update keyframe poses from optimization result
     */
    void updateKeyframePoses(g2o::SparseOptimizer& optimizer, std::vector<KeyFrame*>& keyframes);

    /**
     * @brief Update map point world coordinates
     */
    void updateMapPointsAfterOptimization(const std::vector<MapPoint*>* mappoints,
                                         const std::vector<KeyFrame*>& keyframes);

private:
    Config config_;

    // Component optimizers
    std::unique_ptr<GNSSOptimizer> gnss_optimizer_;
    std::unique_ptr<LoopClosureOptimizer> loop_optimizer_;

    // Statistics
    double last_error_ = 0.0;
    size_t last_edge_count_ = 0;
};

}  // namespace ORB_SLAM3

#endif  // POSE_GRAPH_OPTIMIZER_H
