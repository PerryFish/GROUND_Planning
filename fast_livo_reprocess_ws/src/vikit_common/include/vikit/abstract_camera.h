#ifndef VIKIT_ABSTRACT_CAMERA_H_
#define VIKIT_ABSTRACT_CAMERA_H_

#include <Eigen/Core>

namespace vk {

class AbstractCamera
{
public:
  EIGEN_MAKE_ALIGNED_OPERATOR_NEW
  AbstractCamera(int width, int height) : width_(width), height_(height) {}
  virtual ~AbstractCamera() = default;

  virtual Eigen::Vector3d cam2world(double x, double y) const = 0;
  virtual Eigen::Vector3d cam2world(const Eigen::Vector2d &px) const
  {
    return cam2world(px.x(), px.y());
  }

  virtual Eigen::Vector2d world2cam(const Eigen::Vector3d &xyz) const = 0;

  virtual bool isInFrame(const Eigen::Vector2i &px, int border = 0) const
  {
    return px.x() >= border && px.y() >= border &&
           px.x() < width_ - border && px.y() < height_ - border;
  }

  int width() const { return width_; }
  int height() const { return height_; }
  virtual double fx() const { return 0.0; }
  virtual double fy() const { return 0.0; }
  virtual double cx() const { return 0.0; }
  virtual double cy() const { return 0.0; }
  virtual double scale() const { return 1.0; }

protected:
  int width_;
  int height_;
};

}  // namespace vk

#endif  // VIKIT_ABSTRACT_CAMERA_H_
