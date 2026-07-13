/**
 * Loop Closure Optimizer for FAST-LIVO2
 * 
 * This module integrates loop closure constraints from ORB and Scan Context methods
 * into the huihuan G2o optimization framework.
 * 
 * Strategy:
 * - ORB bag-of-words method is PRIMARY (priority 1)
 * - Scan Context++ is FALLBACK (priority 2, used when lighting is poor)
 */

#ifndef FAST_LIVO_LOOP_CLOSURE_OPTIMIZER_H_
#define FAST_LIVO_LOOP_CLOSURE_OPTIMIZER_H_

#include "G2oTypes_Core.h"

#include <g2o/core/sparse_optimizer.h>
#include <g2o/core/block_solver.h>
#include <g2o/core/optimization_algorithm_levenberg.h>
#include <g2o/solvers/eigen/linear_solver_eigen.h>
#include <g2o/types/sba/types_six_dof_expmap.h>
#include <g2o/core/base_binary_edge.h>
#include <g2o/core/robust_kernel_impl.h>

#include <vector>
#include <map>
#include <set>
#include <memory>
#include <sstream>
#include <Eigen/Core>
#include <Eigen/Geometry>

namespace ORB_SLAM3
{

// Forward declarations
class KeyFrame;
class MapPoint;

// Enum for loop closure strategy
enum class LoopClosureStrategy
{
  STRATEGY_ORB = 0,      ///< ORB-based loop detection
  STRATEGY_SCAN = 1,     ///< Scan Context++ LiDAR-based loop detection
  STRATEGY_HYBRID = 2    ///< Combination of both strategies
};

// Structure for a single loop closure constraint
struct LoopClosureConstraint
{
  // Identification
  uint64_t keyframe_id_from = 0;     ///< Source keyframe ID
  uint64_t keyframe_id_to = 0;       ///< Target keyframe ID
  
  // Strategy and source
  LoopClosureStrategy strategy = LoopClosureStrategy::STRATEGY_ORB;
  
  // Relative pose measurement (from -> to)
  Eigen::Isometry3d relative_pose = Eigen::Isometry3d::Identity();
  
  // ORB matching information
  int orb_matches = 0;               ///< Number of matched ORB features
  int orb_inliers = 0;               ///< Number of RANSAC inliers
  float orb_bow_score = 0.0f;        ///< Bag-of-words similarity score
  
  // Scan Context information
  int scan_inlier_count = 0;         ///< Number of inlier points in ICP
  float scan_pc_score = 0.0f;        ///< Point cloud similarity score
  
  // Covariance/Information matrix (6x6 for SE3)
  Eigen::Matrix<double,6,6> information = Eigen::Matrix<double,6,6>::Identity() * 100.0;
  
  // Check if constraint is valid
  bool isValid() const
  {
    return keyframe_id_from > 0 && keyframe_id_to > 0 && keyframe_id_from != keyframe_id_to;
  }
  
  // Description for logging
  std::string description() const
  {
    std::stringstream ss;
    ss << "LoopClosure(from=" << keyframe_id_from << ", to=" << keyframe_id_to
       << ", strategy=" << static_cast<int>(strategy) << ")";
    return ss.str();
  }
};

inline Eigen::Matrix<double, 6, 1> LoopClosureErrorVector(const g2o::SE3Quat& measurement,
                                                         const g2o::SE3Quat& computed)
{
    Eigen::Matrix<double, 6, 1> error;
    const g2o::SE3Quat se3_error = measurement.inverse() * computed;
    Eigen::AngleAxisd aa(se3_error.rotation().toRotationMatrix());
    error.head<3>() = aa.axis() * aa.angle();
    error.tail<3>() = se3_error.translation();
    return error;
}

// Custom edge for loop closure constraints between two SE3Expmap poses.
// Vertex order is from, to; measurement is T_from.inverse() * T_to.
class EdgeLoopClosure : public g2o::BaseBinaryEdge<6, g2o::SE3Quat, g2o::VertexSE3Expmap, g2o::VertexSE3Expmap>
{
public:
    EIGEN_MAKE_ALIGNED_OPERATOR_NEW
    
    EdgeLoopClosure() {}
    
    bool read(std::istream& is) { return false; }
    bool write(std::ostream& os) const { return false; }
    
    void computeError()
    {
        const g2o::VertexSE3Expmap* v_from = static_cast<const g2o::VertexSE3Expmap*>(_vertices[0]);
        const g2o::VertexSE3Expmap* v_to = static_cast<const g2o::VertexSE3Expmap*>(_vertices[1]);
        
        const g2o::SE3Quat T_from = v_from->estimate();
        const g2o::SE3Quat T_to = v_to->estimate();
        const g2o::SE3Quat se3_computed = T_from.inverse() * T_to;
        _error = LoopClosureErrorVector(_measurement, se3_computed);
    }
    
    void linearizeOplus()
    {
        // Use numerical differentiation (default implementation)
        g2o::BaseBinaryEdge<6, g2o::SE3Quat, g2o::VertexSE3Expmap, g2o::VertexSE3Expmap>::linearizeOplus();
    }
};

// Loop closure edge for the joint PoseGraphOptimizer, whose vertices are
// VertexPose rather than g2o::VertexSE3Expmap.
class EdgeLoopClosurePose : public g2o::BaseBinaryEdge<6, g2o::SE3Quat, VertexPose, VertexPose>
{
public:
    EIGEN_MAKE_ALIGNED_OPERATOR_NEW

    EdgeLoopClosurePose() {}

    bool read(std::istream& is) { return false; }
    bool write(std::ostream& os) const { return false; }

    void computeError()
    {
        const VertexPose* v_from = static_cast<const VertexPose*>(_vertices[0]);
        const VertexPose* v_to = static_cast<const VertexPose*>(_vertices[1]);

        const KeyFramePose& pose_from = v_from->estimate();
        const KeyFramePose& pose_to = v_to->estimate();
        const g2o::SE3Quat T_from(pose_from.Rwb, pose_from.twb);
        const g2o::SE3Quat T_to(pose_to.Rwb, pose_to.twb);
        const g2o::SE3Quat se3_computed = T_from.inverse() * T_to;
        _error = LoopClosureErrorVector(_measurement, se3_computed);
    }

    void linearizeOplus()
    {
        g2o::BaseBinaryEdge<6, g2o::SE3Quat, VertexPose, VertexPose>::linearizeOplus();
    }
};

/**
 * @class LoopClosureOptimizer
 * @brief Optimizes keyframe poses using loop closure constraints from multiple sources
 * 
 * This optimizer wraps g2o and provides:
 * - Conversion from LoopClosureConstraint to g2o edges
 * - Multi-strategy support (ORB and Scan Context)
 * - Robust optimization with Huber kernel for outlier rejection
 * - Integration with existing huihuan G2o optimization pipeline
 */
class LoopClosureOptimizer
{
public:
  /**
   * @brief Configuration parameters for loop closure optimization
   */
  struct Config
  {
    // Optimization parameters
    int max_iterations = 20;              ///< Maximum iterations for optimization
    int min_iterations = 5;               ///< Minimum iterations
    float huber_threshold = 1.0f;         ///< Huber kernel threshold (meters)
    
    // Constraint weighting
    float primary_weight = 1.5f;          ///< Weight multiplier for PRIMARY constraints
    float fallback_weight = 1.0f;         ///< Weight multiplier for FALLBACK constraints
    
    // Information matrix scaling
    float rotation_information_scale = 1000.0f;   ///< Scale for rotation uncertainty
    float translation_information_scale = 100.0f; ///< Scale for translation uncertainty
    
    // Consistency parameters
    int min_constraints_to_optimize = 1;  ///< Minimum constraints before optimizing
    bool verbose = false;                 ///< Print optimization details
  };

public:
  /**
   * @brief Constructor
   * @param config Configuration for optimization
   */
  explicit LoopClosureOptimizer(const Config& config);

  /**
   * @brief Destructor
   */
  ~LoopClosureOptimizer();

  /**
   * @brief Add a single loop closure constraint to pending queue
   * @param constraint The loop closure constraint to add
   * @return True if constraint was accepted, false if invalid
   */
  bool addConstraint(const LoopClosureConstraint& constraint);

  /**
   * @brief Add multiple loop closure constraints
   * @param constraints Vector of constraints
   * @return Number of constraints successfully added
   */
  int addConstraints(const std::vector<LoopClosureConstraint>& constraints);

  /**
   * @brief Clear all pending constraints
   */
  void clearConstraints();

  /**
   * @brief Get number of pending constraints
   */
  size_t constraintCount() const { return pending_constraints_.size(); }

  /**
   * @brief Optimize keyframe poses with current constraints
   * 
   * Creates a new g2o optimizer, adds vertices for keyframes and edges for constraints,
   * then optimizes and returns the results.
   * 
   * @param keyframes Input/Output keyframes with poses to optimize
   * @param mappoints Optional map points for consistency (can be null)
   * @return Number of iterations completed (0 if optimization failed)
   */
  int optimizeLoopClosure(std::vector<KeyFrame*>& keyframes,
                         const std::vector<MapPoint*>* mappoints = nullptr);

  /**
   * @brief Optimize loop closure using existing g2o optimizer
   * 
   * Adds loop closure edges to an existing optimizer graph.
   * Useful for integrating into larger bundle adjustment problems.
   * 
   * @param optimizer The g2o optimizer to add edges to
   * @param keyframes Map of keyframe ID to KeyFrame pointer
   * @return Number of edges added
   */
  int addLoopClosureEdges(g2o::SparseOptimizer& optimizer,
                         const std::map<long unsigned int, KeyFrame*>& keyframes);

  /**
   * @brief Get the latest optimization error
   * @return Chi-square error from last optimization
   */
  double getLastError() const { return last_error_; }

  /**
   * @brief Get number of active constraints used in last optimization
   * @return Count of constraints that were actually used
   */
  size_t getLastConstraintCount() const { return last_constraint_count_; }

  /**
   * @brief Enable/disable verbose output
   */
  void setVerbose(bool verbose) { config_.verbose = verbose; }

  /**
   * @brief Optimize and propagate loop closure to all keyframes
   * 
   * This integrates with huihuan's OptimizeEssentialGraph to:
   * 1. Create g2o graph with loop closure constraints
   * 2. Optimize keyframe poses
   * 3. Propagate optimized poses back to input keyframes
   * 4. Update map points' world coordinates accordingly
   * 
   * @param keyframes All keyframes to be optimized (modified in-place)
   * @param loop_connections Map of loop connections for consistency
   * @param bFixScale Whether to use SE3 (true) or Sim3 (false)
   * @return Number of optimization iterations completed
   */
  int optimizeAndPropagate(std::vector<KeyFrame*>& keyframes,
                          const std::map<KeyFrame*, std::set<KeyFrame*>>& loop_connections,
                          bool bFixScale = true);

  /**
   * @brief Update map points after keyframe pose optimization
   * 
   * Recalculates world coordinates of all map points based on
   * newly optimized keyframe poses.
   * 
   * @param mappoints Map points to update
   * @param keyframes Optimized keyframes
   */
  void updateMapPointsAfterOptimization(const std::vector<MapPoint*>& mappoints,
                                       const std::vector<KeyFrame*>& keyframes);

private:
  /**
   * @brief Create information matrix from constraint confidence
   * @param constraint The constraint
   * @return 6x6 information matrix (SE3)
   */
  Eigen::Matrix<double,6,6> createInformationMatrix(const LoopClosureConstraint& constraint) const;

  /**
   * @brief Check if constraint is valid for optimization
   */
  bool isConstraintValid(const LoopClosureConstraint& constraint) const;

  /**
   * @brief Log constraint information (if verbose)
   */
  void logConstraint(const LoopClosureConstraint& constraint, const std::string& prefix = "") const;

private:
  Config config_;
  std::vector<LoopClosureConstraint> pending_constraints_;
  
  // Statistics from last optimization
  double last_error_ = 0.0;
  size_t last_constraint_count_ = 0;
};

} // namespace ORB_SLAM3

#endif // FAST_LIVO_LOOP_CLOSURE_OPTIMIZER_H_
