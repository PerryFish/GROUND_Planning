#ifndef VIKIT_ATAN_CAMERA_H_
#define VIKIT_ATAN_CAMERA_H_

#include <vikit/pinhole_camera.h>

namespace vk {

class ATANCamera : public PinholeCamera
{
public:
  ATANCamera(int width, int height,
             double fx, double fy, double cx, double cy, double d0 = 0.0)
      : PinholeCamera(width, height, 1.0, fx, fy, cx, cy, d0)
  {
  }
};

}  // namespace vk

#endif  // VIKIT_ATAN_CAMERA_H_
