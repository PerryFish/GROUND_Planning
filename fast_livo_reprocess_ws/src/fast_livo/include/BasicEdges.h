/**
 * BasicEdges.h
 * 
 * Essential g2o edges for FAST-LIVO2 pose-graph optimization
 * 
 * Contains:
 * - EdgeGNSSPosition: GNSS absolute position constraint
 * - EdgeRelativePose: adjacent keyframe odometry constraint
 */

#ifndef BASIC_EDGES_H
#define BASIC_EDGES_H

#include "G2oTypes_Core.h"
#include <g2o/core/base_binary_edge.h>
#include <g2o/core/base_unary_edge.h>

namespace ORB_SLAM3
{

// ============================================================================
// GNSS Position Constraint Edge
// ============================================================================

/**
 * @class EdgeGNSSPosition
 * @brief Unary edge for GNSS absolute position constraint
 *
 * Constrains the world position of a keyframe using GNSS measurements.
 * Rotation is not constrained (only position).
 *
 * Measurement: 3D position in world frame from GNSS
 * Error: Difference between GNSS measurement and keyframe position
 */
class EdgeGNSSPosition : public g2o::BaseUnaryEdge<3, Eigen::Vector3d, VertexPose>
{
public:
    EIGEN_MAKE_ALIGNED_OPERATOR_NEW

    EdgeGNSSPosition() {}

    /// Constructor with GNSS position measurement
    EdgeGNSSPosition(const Eigen::Vector3d& gnss_position)
        : g2o::BaseUnaryEdge<3, Eigen::Vector3d, VertexPose>()
    {
        setMeasurement(gnss_position);
    }

    virtual bool read(std::istream& is) { return false; }
    virtual bool write(std::ostream& os) const { return false; }

    /// Compute position error
    void computeError()
    {
        const VertexPose* v = static_cast<const VertexPose*>(_vertices[0]);
        const Eigen::Vector3d& pos_estimate = v->estimate().twb;
        _error = _measurement - pos_estimate;
    }

    /// Jacobian: dError/dPose = [-I_3x3 | 0_3x3] (only w.r.t. position)
    virtual void linearizeOplus()
    {
        _jacobianOplusXi.setZero();
        // Error is measurement - position (negative sign)
        // d(error)/d(position update) = -I (taking negative of position update)
        _jacobianOplusXi.block<3, 3>(0, 3) = -Eigen::Matrix3d::Identity();
    }

    /// Get Hessian for this edge
    Eigen::Matrix<double, 6, 6> GetHessian()
    {
        linearizeOplus();
        return _jacobianOplusXi.transpose() * information() * _jacobianOplusXi;
    }
};

// ============================================================================
// Relative Pose Constraint Edge
// ============================================================================

/**
 * @class EdgeRelativePose
 * @brief Binary edge for adjacent keyframe odometry constraints
 *
 * The measurement is the relative transform from keyframe i to keyframe j,
 * computed from the fused EKF/LIO/VIO keyframe poses. This keeps the pose graph
 * connected without inserting raw IMU, visual, or LiDAR residuals into the graph.
 */
class EdgeRelativePose : public g2o::BaseBinaryEdge<6, Eigen::Isometry3d, VertexPose, VertexPose>
{
public:
    EIGEN_MAKE_ALIGNED_OPERATOR_NEW

    EdgeRelativePose() {}

    explicit EdgeRelativePose(const Eigen::Isometry3d& relative_pose)
        : g2o::BaseBinaryEdge<6, Eigen::Isometry3d, VertexPose, VertexPose>()
    {
        setMeasurement(relative_pose);
    }

    virtual bool read(std::istream& is) { return false; }
    virtual bool write(std::ostream& os) const { return false; }

    void computeError()
    {
        const VertexPose* vi = static_cast<const VertexPose*>(_vertices[0]);
        const VertexPose* vj = static_cast<const VertexPose*>(_vertices[1]);

        const Eigen::Matrix3d& Ri = vi->estimate().Rwb;
        const Eigen::Vector3d& ti = vi->estimate().twb;
        const Eigen::Matrix3d& Rj = vj->estimate().Rwb;
        const Eigen::Vector3d& tj = vj->estimate().twb;

        Eigen::Matrix3d R_pred = Ri.transpose() * Rj;
        Eigen::Vector3d t_pred = Ri.transpose() * (tj - ti);

        const Eigen::Matrix3d R_meas = _measurement.linear();
        const Eigen::Vector3d t_meas = _measurement.translation();

        _error.head<3>() = LogSO3(R_meas.transpose() * R_pred);
        _error.tail<3>() = R_meas.transpose() * (t_pred - t_meas);
    }

    void linearizeOplus()
    {
        g2o::BaseBinaryEdge<6, Eigen::Isometry3d, VertexPose, VertexPose>::linearizeOplus();
    }
};

}  // namespace ORB_SLAM3

#endif  // BASIC_EDGES_H
