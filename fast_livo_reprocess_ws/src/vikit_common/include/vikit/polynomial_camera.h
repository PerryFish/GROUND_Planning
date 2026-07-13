#ifndef VIKIT_POLYNOMIAL_CAMERA_H_
#define VIKIT_POLYNOMIAL_CAMERA_H_

#include <vikit/pinhole_camera.h>

namespace vk {

class PolynomialCamera : public PinholeCamera
{
public:
  PolynomialCamera(int width, int height,
                   double fx, double fy, double cx, double cy, double skew,
                   double k2 = 0.0, double k3 = 0.0, double k4 = 0.0,
                   double k5 = 0.0, double k6 = 0.0, double k7 = 0.0)
      : PinholeCamera(width, height, 1.0, fx, fy, cx, cy),
        skew_(skew), k2_(k2), k3_(k3), k4_(k4), k5_(k5), k6_(k6), k7_(k7)
  {
  }

private:
  double skew_;
  double k2_;
  double k3_;
  double k4_;
  double k5_;
  double k6_;
  double k7_;
};

}  // namespace vk

#endif  // VIKIT_POLYNOMIAL_CAMERA_H_
