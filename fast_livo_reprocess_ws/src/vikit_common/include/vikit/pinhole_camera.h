#ifndef VIKIT_PINHOLE_CAMERA_H_
#define VIKIT_PINHOLE_CAMERA_H_

#include <vikit/abstract_camera.h>
#include <cmath>
#include <opencv2/core.hpp>

namespace vk {

class PinholeCamera : public AbstractCamera
{
public:
  EIGEN_MAKE_ALIGNED_OPERATOR_NEW
  PinholeCamera(int width, int height, double scale,
                double fx, double fy, double cx, double cy,
                double d0 = 0.0, double d1 = 0.0,
                double d2 = 0.0, double d3 = 0.0)
      : AbstractCamera(width, height),
        scale_(scale), fx_(fx), fy_(fy), cx_(cx), cy_(cy),
        d0_(d0), d1_(d1), d2_(d2), d3_(d3)
  {
  }

  Eigen::Vector3d cam2world(double x, double y) const override
  {
    const double xn = (x / scale_ - cx_) / fx_;
    const double yn = (y / scale_ - cy_) / fy_;
    Eigen::Vector3d ray(xn, yn, 1.0);
    return ray.normalized();
  }

  Eigen::Vector2d world2cam(const Eigen::Vector3d &xyz) const override
  {
    const double z = std::abs(xyz.z()) < 1e-12 ? 1e-12 : xyz.z();
    return Eigen::Vector2d((fx_ * xyz.x() / z + cx_) * scale_,
                           (fy_ * xyz.y() / z + cy_) * scale_);
  }

  double fx() const { return fx_; }
  double fy() const { return fy_; }
  double cx() const { return cx_; }
  double cy() const { return cy_; }
  double scale() const override { return scale_; }

  void undistortImage(const cv::Mat &src, cv::Mat &dst) const
  {
    src.copyTo(dst);
  }

private:
  double scale_;
  double fx_;
  double fy_;
  double cx_;
  double cy_;
  double d0_;
  double d1_;
  double d2_;
  double d3_;
};

}  // namespace vk

#endif  // VIKIT_PINHOLE_CAMERA_H_
