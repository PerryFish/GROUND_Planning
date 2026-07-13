#ifndef DOWN_CAM_PROCESSOR_H
#define DOWN_CAM_PROCESSOR_H

#include "common_lib.h"
#include <pcl/point_cloud.h>
#include <pcl/point_types.h>
#include <opencv2/opencv.hpp>
#include <vikit/pinhole_camera.h>
#include <memory>

// forward declare WLS filter type from OpenCV ximgproc
namespace cv { namespace ximgproc { class DisparityWLSFilter; } }

class FoundationClient;

using namespace std;
using namespace Eigen;
using namespace cv;

// 立体相机配置（下视相机）
struct StereoConfig
{
  double fx = 0.0;
  double fy = 0.0;
  double cx = 0.0;
  double cy = 0.0;
  double baseline = 0.0; // 左右目基线

  // 外参：相机到机体系变换
  Matrix3d extR = Matrix3d::Identity();
  Vector3d extT = Vector3d::Zero();

  // 深度与点云过滤配置
  float min_z = 0.1f;
  float max_z = 5.0f;
  float ground_filter = 0.0f;   // 低于该高度的点视为地面并剔除
  float downsample_res = 0.0f;  // 体素滤波分辨率，0表示不降采样
  
  // 点云半径离群点移除（ROR）配置
  float ror_radius = 0.15f;         // 搜索半径（米）
  int ror_min_neighbors = 5;        // 半径内最少邻居数
  
  // 图像边缘去除配置
  bool enable_image_crop = false;   // 是否启用图像边缘去除
  int crop_border = 0;              // 边缘裁切宽度（像素），0表示不裁切
};

// SGBM视差匹配配置
struct SGBMConfig
{
  int minDisparity = 0;
  int numDisparities = 96;  // 必须是16的倍数
  int blockSize = 7;

  int P1 = 8 * 3 * blockSize * blockSize;
  int P2 = 32 * 3 * blockSize * blockSize;

  int disp12MaxDiff = 1;
  int preFilterCap = 63;
  int uniquenessRatio = 15;
  int speckleWindowSize = 50;
  int speckleRange = 1;
  // WLS smoothing for disparity (optional)
  bool use_wls = false;
  double wls_lambda = 8000.0; // higher lambda -> smoother
  double wls_sigma = 1.5;    // color sigma for WLS
  // Bilateral filter on disparity (optional)
  bool use_bilateral = true;
  int bilateral_d = 9;
  double bilateral_sigma_color = 75.0;
  double bilateral_sigma_space = 75.0;
  // Hole-filling iterations for disparity
  int hole_fill_iterations = 3;
  // Left-Right consistency check (LR-check)
  bool use_lr_check = false;  // whether to perform left-right consistency
  float lr_max_diff = 1.0f;  // max difference (in pixels) to accept consistency
};

class DownCamProcessor
{
public:
  DownCamProcessor();
  ~DownCamProcessor();

  // 初始化
  bool initialize(const string &config_file,
                  const StereoConfig &stereo_cfg,
                  const SGBMConfig &sgbm_cfg,
                  vk::AbstractCamera *cam_l,
                  vk::AbstractCamera *cam_r,
                  rclcpp::Node::SharedPtr node = nullptr);

  // 主处理接口：输入左右图像和当前状态，输出机体系下点云
  void process(const Mat &left_img,
               const Mat &right_img,
               const StatesGroup &current_state,
               PointCloudXYZI::Ptr &output_cloud,
               Mat *out_disp = nullptr,
               PointCloudXYZI::Ptr cam_cloud_out = nullptr);

  // 根据深度图生成地图点（世界坐标系），可用于与现有voxel map融合
  void generateMapPoints(const Mat &depth,
                         const Mat &left_img,
                         const StatesGroup &current_state,
                         vector<pointWithVar> &output_points);

  // 深度可视化（伪彩色）
  void rayCastVisualization(const Mat &depth, Mat &depth_vis);

private:
  void disparityToDepth(const Mat &disp, Mat &depth);
  void depthToPointCloud(const Mat &depth,
                         const Mat &left_img,
                         const StatesGroup &state,
                         PointCloudXYZI::Ptr &cloud);
  // backproject depth to camera frame point cloud (no extR/extT/state applied)
  void depthToPointCloudCamera(const Mat &depth,
                               const Mat &left_img,
                               PointCloudXYZI::Ptr &cam_cloud);
  void filterPointCloud(PointCloudXYZI::Ptr &cloud);
  // 填充视差图中的空洞区域（用邻域可靠视差的均值）
  void fillDisparityHoles(Mat &disp, int max_iterations = 3);
  // 对深度图进行离群点过滤
  void filterDepthOutliers(Mat &depth);
  // 对深度图进行边缘过滤（去除与邻域差异大的点）
  void filterDepthEdges(Mat &depth);
  // 根据配置裁切图像边缘，返回裁切后的ROI区域
  cv::Rect getImageCropROI(int height, int width) const;

private:
  bool is_initialized_;
  rclcpp::Node::SharedPtr node_;
  bool use_foundation_ = true;
  bool enable_pointcloud_ = true; // disable depth->pointcloud for speed if needed
  std::unique_ptr<FoundationClient> foundation_;
  StereoConfig stereo_cfg_;
  SGBMConfig sgbm_cfg_;
  Ptr<StereoSGBM> sgbm_matcher_;
  Ptr<StereoMatcher> right_matcher_;
  cv::Ptr<cv::ximgproc::DisparityWLSFilter> wls_filter_;
  vk::AbstractCamera *cam_l_;
  vk::AbstractCamera *cam_r_;
};

#endif // DOWN_CAM_PROCESSOR_H
