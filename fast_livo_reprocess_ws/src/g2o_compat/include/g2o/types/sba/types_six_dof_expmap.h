#ifndef G2O_TYPES_SBA_TYPES_SIX_DOF_EXPMAP_H_
#define G2O_TYPES_SBA_TYPES_SIX_DOF_EXPMAP_H_

#include <g2o/core/base_vertex.h>
#include <Eigen/Core>
#include <Eigen/Geometry>

namespace g2o {

class SE3Quat
{
public:
  EIGEN_MAKE_ALIGNED_OPERATOR_NEW
  SE3Quat() : q_(Eigen::Quaterniond::Identity()), t_(Eigen::Vector3d::Zero()) {}
  SE3Quat(const Eigen::Matrix3d &R, const Eigen::Vector3d &t)
      : q_(Eigen::Quaterniond(R)), t_(t)
  {
    q_.normalize();
  }
  SE3Quat(const Eigen::Quaterniond &q, const Eigen::Vector3d &t)
      : q_(q), t_(t)
  {
    q_.normalize();
  }
  SE3Quat inverse() const
  {
    Eigen::Quaterniond qi = q_.conjugate();
    return SE3Quat(qi, -(qi * t_));
  }
  SE3Quat operator*(const SE3Quat &other) const
  {
    return SE3Quat(q_ * other.q_, q_ * other.t_ + t_);
  }
  const Eigen::Quaterniond &rotation() const { return q_; }
  const Eigen::Vector3d &translation() const { return t_; }

private:
  Eigen::Quaterniond q_;
  Eigen::Vector3d t_;
};

class VertexSE3Expmap : public BaseVertex<6, SE3Quat>
{
public:
  EIGEN_MAKE_ALIGNED_OPERATOR_NEW
};

}  // namespace g2o

#endif  // G2O_TYPES_SBA_TYPES_SIX_DOF_EXPMAP_H_
