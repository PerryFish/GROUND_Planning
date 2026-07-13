/**
 * G2oTypes_Core.cpp
 * 
 * Implementation of simplified g2o types for FAST-LIVO2 pose-graph optimization
 */

#include "G2oTypes_Core.h"
#include "KeyFrame.h"
// #include "Frame.h"
// #include "Converter.h"

#include <cmath>

namespace ORB_SLAM3
{

// ============================================================================
// KeyFramePose Implementation
// ============================================================================

KeyFramePose::KeyFramePose(KeyFrame* pKF) : its(0)
{
    // Load keyframe pose from LIO filter output
    // KeyFrame stores Rwb (body rotation in world) and twb (body position in world)
    // These come directly from _state.rot_end and _state.pos_end of the LIO state
    
    Eigen::Matrix3d Rwb_kf;
    Eigen::Vector3d twb_kf;
    pKF->GetPose(Rwb_kf, twb_kf);
    
    // Directly use body-frame pose (no conversion needed)
    Rwb = Rwb_kf;
    twb = twb_kf;
}

// NOTE: Frame-based initialization is commented out. 
// The system now primarily uses KeyFrame-based optimization with fused poses.
// If Frame support is needed in the future, implement similar logic to KeyFramePose(KeyFrame*)
// using the Frame's GetPose() method.
// KeyFramePose::KeyFramePose(Frame* pF) : its(0)
// {
//     auto pose = pF->GetPose().cast<double>();
//     Rwb = pose.so3().matrix();
//     twb = pose.translation();
// }

void KeyFramePose::Update(const double* pu)
{
    Eigen::Vector3d ur, ut;
    ur << pu[0], pu[1], pu[2];
    ut << pu[3], pu[4], pu[5];

    // Update body pose using tangent space increment
    twb += Rwb * ut;
    Rwb = Rwb * ExpSO3(ur);

    // Normalize rotation periodically to avoid numerical drift
    its++;
    if (its >= 3)
    {
        Rwb = NormalizeRotation(Rwb);
        its = 0;
    }
}

void KeyFramePose::UpdateW(const double* pu)
{
    Eigen::Vector3d ur, ut;
    ur << pu[0], pu[1], pu[2];
    ut << pu[3], pu[4], pu[5];

    // Update rotation and translation in world frame
    Rwb = Rwb * ExpSO3(ur);
    twb += ut;

    // Periodically normalize rotation
    its++;
    if (its >= 5)
    {
        Rwb = NormalizeRotation(Rwb);
        its = 0;
    }
}

// ============================================================================
// VertexPose::read/write Implementation
// ============================================================================

bool VertexPose::read(std::istream& is)
{
    // For simple pose-graph optimization, we can use a simplified read format
    // Just store rotation (as exponential map) and translation
    Eigen::Vector3d w;
    Eigen::Vector3d t;
    
    for (int i = 0; i < 3; i++)
        is >> w[i];
    for (int i = 0; i < 3; i++)
        is >> t[i];
    
    // Reconstruct KeyFramePose
    Eigen::Matrix3d Rwb = ExpSO3(w);
    
    KeyFramePose pose;
    pose.Rwb = Rwb;
    pose.twb = t;
    pose.its = 0;
    
    _estimate = pose;
    updateCache();

    return true;
}

bool VertexPose::write(std::ostream& os) const
{
    // Write rotation as exponential map (3 params) and translation (3 params)
    Eigen::Vector3d w = LogSO3(_estimate.Rwb);
    
    for (int i = 0; i < 3; i++)
        os << w[i] << " ";
    for (int i = 0; i < 3; i++)
        os << _estimate.twb[i] << " ";

    return os.good();
}

// ============================================================================
// SO3 Math Utilities
// ============================================================================

/**
 * @brief Exponential map from so3 (tangent space) to SO3 (rotation group)
 * Uses Rodrigues' formula for numerical stability
 */
Eigen::Matrix3d ExpSO3(const Eigen::Vector3d& w)
{
    return ExpSO3(w[0], w[1], w[2]);
}

Eigen::Matrix3d ExpSO3(const double x, const double y, const double z)
{
    const double d2 = x * x + y * y + z * z;
    const double d = std::sqrt(d2);

    Eigen::Matrix3d W;
    W << 0.0, -z, y, z, 0.0, -x, -y, x, 0.0;

    if (d < 1e-5)
    {
        // First-order Taylor expansion for small angles
        Eigen::Matrix3d res = Eigen::Matrix3d::Identity() + W + 0.5 * W * W;
        return NormalizeRotation(res);
    }
    else
    {
        // Rodrigues formula
        Eigen::Matrix3d res = Eigen::Matrix3d::Identity() + W * std::sin(d) / d + W * W * (1.0 - std::cos(d)) / d2;
        return NormalizeRotation(res);
    }
}

/**
 * @brief Logarithm map from SO3 to so3
 * Inverse of exponential map
 */
Eigen::Vector3d LogSO3(const Eigen::Matrix3d& R)
{
    const double tr = R(0, 0) + R(1, 1) + R(2, 2);
    Eigen::Vector3d w;
    w << (R(2, 1) - R(1, 2)) / 2, (R(0, 2) - R(2, 0)) / 2, (R(1, 0) - R(0, 1)) / 2;
    const double costheta = (tr - 1.0) * 0.5;

    if (costheta > 1 || costheta < -1)
        return w;

    const double theta = std::acos(costheta);
    const double s = std::sin(theta);

    if (std::fabs(s) < 1e-5)
        return w;
    else
        return theta * w / s;
}

/**
 * @brief Right Jacobian of SO3 exponential map
 * Jr(w) = I + (1-cos(|w|))/|w|^2 * [w]_x + (|w|-sin(|w|))/|w|^3 * [w]_x^2
 */
Eigen::Matrix3d RightJacobianSO3(const Eigen::Vector3d& v)
{
    return RightJacobianSO3(v[0], v[1], v[2]);
}

Eigen::Matrix3d RightJacobianSO3(const double x, const double y, const double z)
{
    const double d2 = x * x + y * y + z * z;
    const double d = std::sqrt(d2);

    Eigen::Matrix3d W;
    W << 0.0, -z, y, z, 0.0, -x, -y, x, 0.0;

    if (d < 1e-5)
    {
        return Eigen::Matrix3d::Identity();
    }
    else
    {
        return Eigen::Matrix3d::Identity() - W * (1.0 - std::cos(d)) / d2 + W * W * (d - std::sin(d)) / (d2 * d);
    }
}

/**
 * @brief Inverse of Right Jacobian of SO3
 */
Eigen::Matrix3d InverseRightJacobianSO3(const Eigen::Vector3d& v)
{
    return InverseRightJacobianSO3(v[0], v[1], v[2]);
}

Eigen::Matrix3d InverseRightJacobianSO3(const double x, const double y, const double z)
{
    const double d2 = x * x + y * y + z * z;
    const double d = std::sqrt(d2);

    Eigen::Matrix3d W;
    W << 0.0, -z, y, z, 0.0, -x, -y, x, 0.0;

    if (d < 1e-5)
    {
        return Eigen::Matrix3d::Identity();
    }
    else
    {
        return Eigen::Matrix3d::Identity() + W / 2 +
               W * W * (1.0 / d2 - (1.0 + std::cos(d)) / (2.0 * d * std::sin(d)));
    }
}

/**
 * @brief Skew-symmetric matrix from vector (cross product form)
 */
Eigen::Matrix3d Skew(const Eigen::Vector3d& w)
{
    Eigen::Matrix3d W;
    W << 0.0, -w[2], w[1], w[2], 0.0, -w[0], -w[1], w[0], 0.0;
    return W;
}

}  // namespace ORB_SLAM3
