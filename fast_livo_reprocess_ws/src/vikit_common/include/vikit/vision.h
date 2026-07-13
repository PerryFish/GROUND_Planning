#ifndef VIKIT_VISION_H_
#define VIKIT_VISION_H_

#include <algorithm>
#include <opencv2/core.hpp>
#include <opencv2/imgproc.hpp>

namespace vk {

inline float interpolateMat_8u(const cv::Mat &mat, double u, double v)
{
  if (mat.empty()) return 0.0f;
  const int x = static_cast<int>(std::floor(u));
  const int y = static_cast<int>(std::floor(v));
  if (x < 0 || y < 0 || x + 1 >= mat.cols || y + 1 >= mat.rows) return 0.0f;
  const double dx = u - x;
  const double dy = v - y;
  const auto p00 = static_cast<double>(mat.at<unsigned char>(y, x));
  const auto p10 = static_cast<double>(mat.at<unsigned char>(y, x + 1));
  const auto p01 = static_cast<double>(mat.at<unsigned char>(y + 1, x));
  const auto p11 = static_cast<double>(mat.at<unsigned char>(y + 1, x + 1));
  return static_cast<float>((1.0 - dx) * (1.0 - dy) * p00 +
                            dx * (1.0 - dy) * p10 +
                            (1.0 - dx) * dy * p01 +
                            dx * dy * p11);
}

inline void halfSample(const cv::Mat &in, cv::Mat &out)
{
  cv::resize(in, out, cv::Size(in.cols / 2, in.rows / 2), 0.0, 0.0, cv::INTER_AREA);
}

inline float shiTomasiScore(const cv::Mat &img, int u, int v)
{
  constexpr int halfbox = 4;
  if (u < halfbox || v < halfbox || u >= img.cols - halfbox || v >= img.rows - halfbox) {
    return 0.0f;
  }
  double dXX = 0.0, dYY = 0.0, dXY = 0.0;
  for (int y = v - halfbox; y <= v + halfbox; ++y) {
    for (int x = u - halfbox; x <= u + halfbox; ++x) {
      const double dx = static_cast<double>(img.at<unsigned char>(y, x + 1)) -
                        static_cast<double>(img.at<unsigned char>(y, x - 1));
      const double dy = static_cast<double>(img.at<unsigned char>(y + 1, x)) -
                        static_cast<double>(img.at<unsigned char>(y - 1, x));
      dXX += dx * dx;
      dYY += dy * dy;
      dXY += dx * dy;
    }
  }
  const double tr = dXX + dYY;
  const double det = dXX * dYY - dXY * dXY;
  const double disc = std::max(0.0, tr * tr - 4.0 * det);
  return static_cast<float>(0.5 * (tr - std::sqrt(disc)));
}

}  // namespace vk

#endif  // VIKIT_VISION_H_
