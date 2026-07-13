/**
 * G2oTypes_Core.h
 * 
 * Simplified g2o types for pose-graph optimization in FAST-LIVO2
 * 
 * Contains only essential components for keyframe pose optimization:
 * - KeyFramePose: Multi-sensor fused pose representation (position + rotation)
 * - VertexPose: Optimizable pose vertex
 * - Math utilities for SO3 operations
 * 
 * This is the core module used by:
 * - GNSSOptimizer (for GNSS position constraints)
 * - LoopClosureOptimizer (for loop closure constraints)
 * - PoseGraphOptimizer (for joint optimization)
 * 
 * Note: IMU preintegration constraints have been removed. The system now
 * optimizes pose-graph using multi-sensor fused odometry estimates and external
 * constraints (GNSS, loop closures, etc.).
 */

#ifndef G2O_TYPES_CORE_H
#define G2O_TYPES_CORE_H

#include <g2o/core/base_vertex.h>
#include <g2o/core/base_binary_edge.h>
#include <g2o/core/base_unary_edge.h>
#include <g2o/core/base_multi_edge.h>

#include <opencv2/core/core.hpp>
#include <Eigen/Core>
#include <Eigen/Geometry>
#include <Eigen/Dense>

// #include <Frame.h>
// #include <KeyFrame.h>
// #include "Converter.h"
#include <math.h>

namespace ORB_SLAM3
{

class KeyFrame;
class Frame;
class GeometricCamera;

// ============================================================================
// Typedef for eigen vectors
// ============================================================================
typedef Eigen::Matrix<double, 6, 1> Vector6d;
typedef Eigen::Matrix<double, 9, 1> Vector9d;

// ============================================================================
// SO3 Math Utilities
// ============================================================================

/// Exponential map from so3 to SO3 (Rodrigues formula)
Eigen::Matrix3d ExpSO3(const double x, const double y, const double z);
Eigen::Matrix3d ExpSO3(const Eigen::Vector3d& w);

/// Logarithm map from SO3 to so3
Eigen::Vector3d LogSO3(const Eigen::Matrix3d& R);

/// Right Jacobian of SO3 (for linearization)
Eigen::Matrix3d RightJacobianSO3(const Eigen::Vector3d& v);
Eigen::Matrix3d RightJacobianSO3(const double x, const double y, const double z);

/// Inverse Right Jacobian of SO3
Eigen::Matrix3d InverseRightJacobianSO3(const Eigen::Vector3d& v);
Eigen::Matrix3d InverseRightJacobianSO3(const double x, const double y, const double z);

/// Skew-symmetric matrix from vector (cross product)
Eigen::Matrix3d Skew(const Eigen::Vector3d& w);

/// Normalize rotation matrix using SVD
template<typename T = double>
Eigen::Matrix<T, 3, 3> NormalizeRotation(const Eigen::Matrix<T, 3, 3>& R)
{
    Eigen::JacobiSVD<Eigen::Matrix<T, 3, 3>> svd(R, Eigen::ComputeFullU | Eigen::ComputeFullV);
    return svd.matrixU() * svd.matrixV().transpose();
}

// ============================================================================
// IMU Pose Parameterization
// ============================================================================

/**
 * @class KeyFramePose
 * @brief Keyframe pose from multi-sensor fusion output
 *
 * Stores the essential pose information for pose-graph optimization:
 * - Rwb: Rotation from body to world (from filtered odometry)
 * - twb: Translation from body to world (from filtered odometry)
 * 
 * Note: This class represents the fused pose estimate from the LiDAR-Inertial-Visual
 * odometry system, which combines measurements from all sensors (LiDAR, IMU, Camera).
 * The pose comes from KeyFrame::GetPose() which returns the optimized pose (Tcw).
 */
class KeyFramePose
{
public:
    EIGEN_MAKE_ALIGNED_OPERATOR_NEW

    KeyFramePose() {}
    KeyFramePose(KeyFrame* pKF);
    KeyFramePose(Frame* pF);

    /// Update pose using increment in camera frame (tangent space)
    void Update(const double* pu);

    /// Update pose using increment in world frame (tangent space)
    void UpdateW(const double* pu);

public:
    // Camera/body pose in world frame
    Eigen::Matrix3d Rwb;  ///< Rotation from body to world
    Eigen::Vector3d twb;  ///< Translation from body to world

    int its;  ///< Iteration counter
};

// ============================================================================
// G2O Vertices
// ============================================================================

/**
 * @class VertexPose
 * @brief 6-DOF pose vertex: (rotation, translation)
 *
 * Parameterization:
 * - Rotation: 3D tangent space (exponential map to SO3)
 * - Translation: 3D Euclidean space
 *
 * Used for optimizing keyframe poses in pose-graph optimization.
 * The estimate is initialized from the multi-sensor fused poses of keyframes.
 */
class VertexPose : public g2o::BaseVertex<6, KeyFramePose>
{
public:
    EIGEN_MAKE_ALIGNED_OPERATOR_NEW

    VertexPose() {}
    VertexPose(KeyFrame* pKF)
    {
        setEstimate(KeyFramePose(pKF));
    }
    VertexPose(Frame* pF)
    {
        setEstimate(KeyFramePose(pF));
    }

    virtual bool read(std::istream& is);
    virtual bool write(std::ostream& os) const;

    virtual void setToOriginImpl() {}

    virtual void oplusImpl(const double* update_)
    {
        _estimate.Update(update_);
        updateCache();
    }
};

}  // namespace ORB_SLAM3

#endif  // G2O_TYPES_CORE_H
