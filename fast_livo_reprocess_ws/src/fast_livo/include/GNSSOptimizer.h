/**
 * GNSSOptimizer.h
 * 
 * GNSS-based pose optimization for FAST-LIVO2
 * 
 * Optimizes keyframe poses using GNSS absolute position constraints.
 * Typical usage flow:
 * 1. Create optimizer with configuration
 * 2. Add keyframes with GNSS measurements
 * 3. Call optimize() to refine positions
 */

#ifndef GNSS_OPTIMIZER_H
#define GNSS_OPTIMIZER_H

#include "G2oTypes_Core.h"
#include "BasicEdges.h"

#include <g2o/core/sparse_optimizer.h>
#include <g2o/core/block_solver.h>
#include <g2o/core/optimization_algorithm_levenberg.h>
#include <g2o/solvers/eigen/linear_solver_eigen.h>
#include <g2o/types/sba/types_six_dof_expmap.h>
#include <g2o/core/robust_kernel_impl.h>

#include <vector>
#include <map>
#include <memory>
#include <Eigen/Core>

namespace ORB_SLAM3
{

class KeyFrame;

/**
 * @struct GNSSConstraint
 * @brief Single GNSS position measurement for a keyframe
 */
struct GNSSConstraint
{
    long unsigned int keyframe_id;  ///< Keyframe identifier
    Eigen::Vector3d position;       ///< GNSS position in world frame
    Eigen::Matrix3d covariance;     ///< Position uncertainty (3x3)
    double timestamp;               ///< Measurement time
    int signal_quality;             ///< GNSS signal quality (0-100)

    GNSSConstraint(long unsigned int kf_id,
                   const Eigen::Vector3d& pos,
                   const Eigen::Matrix3d& cov = Eigen::Matrix3d::Identity())
        : keyframe_id(kf_id), position(pos), covariance(cov), timestamp(0.0), signal_quality(100)
    {
    }
};

/**
 * @class GNSSOptimizer
 * @brief Optimizes keyframe poses using GNSS absolute position constraints
 *
 * This optimizer:
 * - Accepts GNSS measurements (absolute position in world frame)
 * - Refines keyframe positions to match GNSS observations
 * - Optionally uses robust estimation (Cauchy kernel) to reject outliers
 * - Integrates seamlessly with pose-graph optimization
 *
 * Key methods:
 * - addConstraint(): Add single GNSS measurement
 * - addConstraints(): Add multiple measurements
 * - optimize(): Optimize poses with current constraints
 * - clear(): Reset optimizer state
 */
class GNSSOptimizer
{
public:
    /**
     * @struct Config
     * @brief Configuration parameters for GNSS optimization
     */
    struct Config
    {
        int max_iterations = 20;           ///< Maximum optimization iterations
        float outlier_threshold = 2.0f;    ///< Outlier threshold in meters
        float information_scale = 100.0f;  ///< Information matrix scale factor
        bool use_robust_kernel = true;     ///< Use Cauchy kernel for outlier rejection
        bool verbose = false;              ///< Print detailed optimization info
    };

public:
    GNSSOptimizer();

    /**
     * @brief Constructor
     * @param config Configuration parameters
     */
    explicit GNSSOptimizer(const Config& config);

    /**
     * @brief Destructor
     */
    ~GNSSOptimizer();

    /**
     * @brief Add a single GNSS constraint
     * @param constraint The GNSS measurement
     * @return True if constraint was added successfully
     */
    bool addConstraint(const GNSSConstraint& constraint);

    /**
     * @brief Add multiple GNSS constraints
     * @param constraints Vector of GNSS measurements
     * @return Number of constraints successfully added
     */
    int addConstraints(const std::vector<GNSSConstraint>& constraints);

    /**
     * @brief Optimize keyframe positions with GNSS constraints
     * @param keyframes Vector of keyframes to optimize
     * @return Number of iterations completed (0 if failed)
     */
    int optimize(std::vector<KeyFrame*>& keyframes);

    /**
     * @brief Optimize with existing g2o optimizer
     * 
     * Adds GNSS edges to an external optimizer graph.
     * Useful for joint optimization with other constraints.
     * 
     * @param optimizer The g2o optimizer to add edges to
     * @param keyframes Map from keyframe ID to KeyFrame pointer
     * @return Number of edges added
     */
    int addEdges(g2o::SparseOptimizer& optimizer,
                 const std::map<long unsigned int, KeyFrame*>& keyframes);

    /**
     * @brief Clear all pending constraints
     */
    void clearConstraints() { pending_constraints_.clear(); }

    /**
     * @brief Get number of pending constraints
     */
    size_t constraintCount() const { return pending_constraints_.size(); }

    /**
     * @brief Get chi-square error from last optimization
     */
    double getLastError() const { return last_error_; }

    /**
     * @brief Set verbosity level
     */
    void setVerbose(bool verbose) { config_.verbose = verbose; }

private:
    /**
     * @brief Validate GNSS constraint
     * @param constraint The constraint to validate
     * @return True if constraint is valid
     */
    bool isConstraintValid(const GNSSConstraint& constraint) const;

    /**
     * @brief Log constraint information (if verbose)
     */
    void logConstraint(const GNSSConstraint& constraint, const std::string& prefix = "") const;

    /**
     * @brief Create information matrix from covariance
     */
    Eigen::Matrix3d createInformationMatrix(const GNSSConstraint& constraint) const;

private:
    Config config_;
    std::vector<GNSSConstraint> pending_constraints_;
    double last_error_ = 0.0;
};

}  // namespace ORB_SLAM3

#endif  // GNSS_OPTIMIZER_H
