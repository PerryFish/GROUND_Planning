/**
 * Optimizer.h
 * 
 * FAST-LIVO2 Optimization Interface
 * 
 * This module provides simplified pose graph optimization for FAST-LIVO2.
 * 
 * Optimization constraints:
 * - IMU preintegration (consecutive keyframes)
 * - GNSS absolute position (GPS/RTK)
 * - Loop closure (from ORB or Scan Context)
 * 
 * This header is maintained for backward compatibility. New code should use
 * PoseGraphOptimizer directly for full flexibility.
 */

#ifndef OPTIMIZER_H
#define OPTIMIZER_H

#include "PoseGraphOptimizer.h"

#include <math.h>
#include <vector>
#include <memory>

namespace IMU { class Preintegrated; }

namespace ORB_SLAM3
{

class LoopClosing;

/**
 * @class Optimizer
 * @brief Lightweight optimizer interface for FAST-LIVO2
 * 
 * This class provides static methods for pose-graph optimization.
 * It delegates to PoseGraphOptimizer for the actual optimization work.
 * 
 * Currently used for:
 * - Pose optimization with multiple constraint types
 * - Incremental pose updates
 * - Loop closure integration
 * 
 * DEPRECATED FUNCTIONS:
 * The following functions have been removed as they are not needed for GNSS+IMU+LoopClosure optimization:
 * - BundleAdjustment (visual feature optimization)
 * - GlobalBundleAdjustment
 * - FullInertialBA
 * - LocalBundleAdjustment (all variants)
 * - PoseOptimization (frame-to-frame tracking)
 * - PoseInertialOptimization*
 * - OptimizeEssentialGraph (all variants)
 * - OptimizeSim3
 * - LocalInertialBA
 * - MergeInertialBA
 * - Marginalize
 * - InertialOptimization (all variants)
 */
class Optimizer
{
public:
    /**
     * @brief Optimize keyframe poses using all available constraints
     * 
     * Combines IMU, GNSS, and loop closure constraints for unified optimization.
     * This is the primary entry point for pose-graph optimization in FAST-LIVO2.
     * 
     * @param keyframes All keyframes to optimize (modified in-place with new poses)
     * @param mappoints Optional: map points for consistency update
     * @param max_iterations Maximum optimization iterations
     * @param verbose Enable detailed output
     * @return Number of iterations completed (0 if optimization failed)
     * 
     * Example usage:
     * \code
     * std::vector<KeyFrame*> all_keyframes = map->GetAllKeyFrames();
     * std::vector<MapPoint*> all_mappoints = map->GetAllMapPoints();
     * int iterations = Optimizer::OptimizePoseGraph(all_keyframes, &all_mappoints);
     * \endcode
     */
    static int OptimizePoseGraph(std::vector<KeyFrame*>& keyframes,
                                const std::vector<MapPoint*>* mappoints = nullptr,
                                int max_iterations = 20, bool verbose = false);

    /**
     * @brief Add IMU constraint between two keyframes
     * 
     * Should be called before OptimizePoseGraph() to register IMU preintegration
     * constraints between consecutive keyframes.
     * 
     * @param keyframe_from First keyframe ID
     * @param keyframe_to Second keyframe ID
     * @param preintegration Preintegrated IMU measurements
     * @return True if constraint was added successfully
     * 
     * @see PoseGraphOptimizer::addIMUConstraint()
     */
    // NOTE: IMU constraint support is not yet implemented in PoseGraphOptimizer
    // static bool AddIMUConstraint(long unsigned int keyframe_from, long unsigned int keyframe_to,
    //                             IMU::Preintegrated* preintegration);

    /**
     * @brief Add GNSS position constraint for a keyframe
     * 
     * Registers an absolute position measurement from GNSS (GPS/RTK) for a keyframe.
     * 
     * @param keyframe_id The keyframe identifier
     * @param position 3D position in world frame from GNSS
     * @param covariance Position measurement uncertainty (3x3)
     * @param signal_quality Signal quality 0-100 (100=best)
     * @return True if constraint was added successfully
     * 
     * @see PoseGraphOptimizer::addGNSSConstraint()
     */
    static bool AddGNSSConstraint(long unsigned int keyframe_id, const Eigen::Vector3d& position,
                                 const Eigen::Matrix3d& covariance = Eigen::Matrix3d::Identity(),
                                 int signal_quality = 100);

    /**
     * @brief Add loop closure constraint
     * 
     * Registers a pose relationship detected between two non-consecutive keyframes
     * (usually from ORB bag-of-words or Scan Context matching).
     * 
     * @param constraint The loop closure constraint
     * @return True if constraint was added successfully
     * 
     * @see LoopClosureConstraint
     * @see PoseGraphOptimizer::addLoopConstraint()
     */
    static bool AddLoopConstraint(const LoopClosureConstraint& constraint);

    /**
     * @brief Clear all constraint buffers
     * 
     * Clears pending IMU, GNSS, and loop closure constraints.
     * Call this after optimization to prepare for the next batch.
     */
    static void ClearConstraints();

    /**
     * @brief Get number of pending constraints
     * @return Total count of all pending constraints
     */
    static size_t GetConstraintCount();

private:
    /// Internal pose-graph optimizer instance
    static std::unique_ptr<PoseGraphOptimizer> s_optimizer;

    EIGEN_MAKE_ALIGNED_OPERATOR_NEW;
};

}  // namespace ORB_SLAM3

#endif  // OPTIMIZER_H
