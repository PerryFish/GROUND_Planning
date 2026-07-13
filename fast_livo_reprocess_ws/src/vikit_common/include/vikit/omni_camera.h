#ifndef VIKIT_OMNI_CAMERA_H_
#define VIKIT_OMNI_CAMERA_H_

#include <vikit/pinhole_camera.h>
#include <string>

namespace vk {

class OmniCamera : public PinholeCamera
{
public:
  explicit OmniCamera(const std::string &)
      : PinholeCamera(0, 0, 1.0, 1.0, 1.0, 0.0, 0.0)
  {
  }
};

}  // namespace vk

#endif  // VIKIT_OMNI_CAMERA_H_
