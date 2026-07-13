#ifndef VIKIT_EQUIDISTANT_CAMERA_H_
#define VIKIT_EQUIDISTANT_CAMERA_H_

#include <vikit/pinhole_camera.h>

namespace vk {

class EquidistantCamera : public PinholeCamera
{
public:
  EquidistantCamera(int width, int height, double scale,
                    double fx, double fy, double cx, double cy,
                    double k1 = 0.0, double k2 = 0.0,
                    double k3 = 0.0, double k4 = 0.0)
      : PinholeCamera(width, height, scale, fx, fy, cx, cy),
        k1_(k1), k2_(k2), k3_(k3), k4_(k4)
  {
  }

private:
  double k1_;
  double k2_;
  double k3_;
  double k4_;
};

}  // namespace vk

#endif  // VIKIT_EQUIDISTANT_CAMERA_H_
