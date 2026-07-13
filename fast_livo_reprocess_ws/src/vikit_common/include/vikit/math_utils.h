#ifndef VIKIT_MATH_UTILS_H_
#define VIKIT_MATH_UTILS_H_

#include <Eigen/Core>
#include <cmath>

namespace vk {

inline double norm_max(const Eigen::VectorXd &v)
{
  return v.cwiseAbs().maxCoeff();
}

inline double rad2deg(double rad) { return rad * 180.0 / M_PI; }
inline double deg2rad(double deg) { return deg * M_PI / 180.0; }

}  // namespace vk

#endif  // VIKIT_MATH_UTILS_H_
