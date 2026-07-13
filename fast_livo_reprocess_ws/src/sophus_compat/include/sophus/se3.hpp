#ifndef SOPHUS_SE3_HPP_
#define SOPHUS_SE3_HPP_

#include <Eigen/Core>
#include <Eigen/Geometry>

namespace Sophus {

template <typename Scalar>
class SE3
{
public:
  EIGEN_MAKE_ALIGNED_OPERATOR_NEW
  using Matrix3 = Eigen::Matrix<Scalar, 3, 3>;
  using Vector3 = Eigen::Matrix<Scalar, 3, 1>;
  using Quaternion = Eigen::Quaternion<Scalar>;

  SE3() : q_(Quaternion::Identity()), t_(Vector3::Zero()) {}
  SE3(const Matrix3 &R, const Vector3 &t) : q_(Quaternion(R)), t_(t)
  {
    q_.normalize();
  }
  SE3(const Quaternion &q, const Vector3 &t) : q_(q), t_(t)
  {
    q_.normalize();
  }

  const Vector3 &translation() const { return t_; }
  Vector3 &translation() { return t_; }
  Matrix3 rotationMatrix() const { return q_.toRotationMatrix(); }
  const Quaternion &unit_quaternion() const { return q_; }

  SE3 inverse() const
  {
    Quaternion qi = q_.conjugate();
    return SE3(qi, -(qi * t_));
  }

  Vector3 operator*(const Vector3 &p) const
  {
    return q_ * p + t_;
  }

  SE3 operator*(const SE3 &other) const
  {
    return SE3(q_ * other.q_, q_ * other.t_ + t_);
  }

private:
  Quaternion q_;
  Vector3 t_;
};

using SE3d = SE3<double>;
using SE3f = SE3<float>;

}  // namespace Sophus

#endif  // SOPHUS_SE3_HPP_
