/* 
This file is part of FAST-LIVO2: Fast, Direct LiDAR-Inertial-Visual Odometry.

Developer: Chunran Zheng <zhengcr@connect.hku.hk>

For commercial use, please contact me at <zhengcr@connect.hku.hk> or
Prof. Fu Zhang at <fuzhang@hku.hk>.

This file is subject to the terms and conditions outlined in the 'LICENSE' file,
which is included as part of this source code package.
*/

#include "LIVMapper.h"
#include <pcl/common/io.h>
#include <pcl/filters/voxel_grid.h>
#include <pcl/kdtree/kdtree_flann.h>
#include <pcl/registration/icp.h>
#include <std_msgs/msg/int32_multi_array.hpp>
#include <algorithm>
#include <cmath>
#include <fstream>
#include <limits>
#include <unordered_map>

namespace {
constexpr double kEulerRadToDegApprox = 57.3;
constexpr double kWgs84A = 6378137.0;
constexpr double kWgs84E2 = 6.69437999014e-3;
constexpr double kDegToRad = 0.017453292519943295;
constexpr size_t kMaxLidarBufferSize = 100;
constexpr size_t kMaxImageBufferSize = 10;
constexpr size_t kMaxImuBufferSize = 5000;
constexpr size_t kMaxPropImuBufferSize = 5000;

inline void WriteStateLine(std::ostream &os,
                           const double rel_time,
                           const V3D &euler_rad,
                           const StatesGroup &state,
                           const size_t feats_undistort_size,
                           const bool append_feats_undistort_size)
{
  os << std::setw(20) << rel_time << " " << (euler_rad.transpose() * kEulerRadToDegApprox) << " "
     << state.pos_end.transpose() << " " << state.vel_end.transpose() << " " << state.bias_g.transpose() << " "
     << state.bias_a.transpose() << " " << V3D(state.inv_expo_time, 0, 0).transpose();
  if (append_feats_undistort_size) os << " " << feats_undistort_size;
  os << std::endl;
}

inline bool ShouldEnableVioPlotFlag(const double rel_time, const double plot_time, const int frame_cnt)
{
  // NOTE: keep `frame_cnt / 2` integer division as-is to preserve behavior.
  return fabs(rel_time - plot_time) < (frame_cnt / 2 * 0.1);
}

inline bool FileExists(const std::string &path)
{
  std::ifstream file(path.c_str(), std::ios::in | std::ios::binary);
  return file.good();
}

inline std::string ResolveRootRelativePath(const std::string &path)
{
  if (path.empty() || path.front() == '/') return path;
  if (FileExists(path)) return path;

  const std::string root_path = std::string(ROOT_DIR) + path;
  if (FileExists(root_path)) return root_path;

  return path;
}

inline void UpdateImuPropagationStateIfEnabled(const bool imu_prop_enable,
                                               const StatesGroup &state,
                                               const double state_time,
                                               bool &ekf_finish_once,
                                               StatesGroup &latest_ekf_state,
                                               double &latest_ekf_time,
                                               bool &state_update_flg)
{
  if (!imu_prop_enable) return;
  ekf_finish_once = true;
  latest_ekf_state = state;
  latest_ekf_time = state_time;
  state_update_flg = true;
}

inline Eigen::Isometry3d MakePose(const Eigen::Matrix3d &Rwb,
                                  const Eigen::Vector3d &twb)
{
  Eigen::Isometry3d pose = Eigen::Isometry3d::Identity();
  pose.linear() = Rwb;
  pose.translation() = twb;
  return pose;
}

struct IcpVoxelKey
{
  int x = 0;
  int y = 0;
  int z = 0;

  bool operator==(const IcpVoxelKey &other) const
  {
    return x == other.x && y == other.y && z == other.z;
  }
};

struct IcpVoxelKeyHash
{
  size_t operator()(const IcpVoxelKey &key) const
  {
    size_t seed = 0;
    seed ^= std::hash<int>()(key.x) + 0x9e3779b9 + (seed << 6) + (seed >> 2);
    seed ^= std::hash<int>()(key.y) + 0x9e3779b9 + (seed << 6) + (seed >> 2);
    seed ^= std::hash<int>()(key.z) + 0x9e3779b9 + (seed << 6) + (seed >> 2);
    return seed;
  }
};

using IcpVoxelIndex = std::unordered_map<IcpVoxelKey, std::vector<int>, IcpVoxelKeyHash>;

inline IcpVoxelKey MakeIcpVoxelKey(const Eigen::Vector3f &point, const double voxel_size)
{
  const double inv = 1.0 / std::max(1e-3, voxel_size);
  return {static_cast<int>(std::floor(point.x() * inv)),
          static_cast<int>(std::floor(point.y() * inv)),
          static_cast<int>(std::floor(point.z() * inv))};
}

inline PointCloudXYZI::Ptr DownsampleFinitePointCloudSimple(const PointCloudXYZI::Ptr &cloud,
                                                            const double leaf_size)
{
  PointCloudXYZI::Ptr downsampled(new PointCloudXYZI());
  if (!cloud) return downsampled;

  std::unordered_map<IcpVoxelKey, PointType, IcpVoxelKeyHash> voxels;
  voxels.reserve(cloud->size());
  for (const auto &point : cloud->points)
  {
    if (!std::isfinite(point.x) ||
        !std::isfinite(point.y) ||
        !std::isfinite(point.z) ||
        !std::isfinite(point.intensity))
    {
      continue;
    }

    const Eigen::Vector3f p(point.x, point.y, point.z);
    const IcpVoxelKey key = MakeIcpVoxelKey(p, leaf_size);
    if (voxels.find(key) == voxels.end())
    {
      voxels.emplace(key, point);
    }
  }

  downsampled->reserve(voxels.size());
  for (const auto &kv : voxels)
  {
    downsampled->push_back(kv.second);
  }
  downsampled->width = static_cast<uint32_t>(downsampled->size());
  downsampled->height = 1;
  downsampled->is_dense = true;
  return downsampled;
}

inline IcpVoxelIndex BuildIcpVoxelIndex(const PointCloudXYZI::Ptr &target,
                                        const double voxel_size)
{
  IcpVoxelIndex index;
  if (!target) return index;
  index.reserve(target->size());
  for (size_t i = 0; i < target->size(); ++i)
  {
    const auto &point = target->points[i];
    const Eigen::Vector3f p(point.x, point.y, point.z);
    index[MakeIcpVoxelKey(p, voxel_size)].push_back(static_cast<int>(i));
  }
  return index;
}

inline bool FindNearestInVoxelIndex(const PointCloudXYZI::Ptr &target,
                                    const IcpVoxelIndex &index,
                                    const Eigen::Vector3f &query,
                                    const double voxel_size,
                                    const float max_dist_sq,
                                    int &best_index,
                                    float &best_dist_sq)
{
  if (!target || index.empty() || !query.allFinite()) return false;

  const IcpVoxelKey center = MakeIcpVoxelKey(query, voxel_size);
  best_index = -1;
  best_dist_sq = max_dist_sq;

  for (int dx = -1; dx <= 1; ++dx)
  {
    for (int dy = -1; dy <= 1; ++dy)
    {
      for (int dz = -1; dz <= 1; ++dz)
      {
        const IcpVoxelKey key{center.x + dx, center.y + dy, center.z + dz};
        auto it = index.find(key);
        if (it == index.end()) continue;

        for (int idx : it->second)
        {
          if (idx < 0 || idx >= static_cast<int>(target->size())) continue;
          const auto &point = target->points[idx];
          const Eigen::Vector3f candidate(point.x, point.y, point.z);
          const float dist_sq = (query - candidate).squaredNorm();
          if (dist_sq < best_dist_sq)
          {
            best_dist_sq = dist_sq;
            best_index = idx;
          }
        }
      }
    }
  }

  return best_index >= 0;
}

inline int CountAlignedInliers(const PointCloudXYZI::Ptr &source,
                               const PointCloudXYZI::Ptr &target,
                               const Eigen::Matrix4f &source_to_target,
                               const double max_correspondence_dist)
{
  if (!source || !target || source->empty() || target->empty()) return 0;

  const IcpVoxelIndex target_index = BuildIcpVoxelIndex(target, max_correspondence_dist);
  const float max_dist_sq = static_cast<float>(max_correspondence_dist * max_correspondence_dist);
  int inlier_count = 0;

  for (const auto &point : source->points)
  {
    Eigen::Vector4f p(point.x, point.y, point.z, 1.0f);
    Eigen::Vector4f p_aligned = source_to_target * p;
    if (!p_aligned.allFinite()) continue;

    int best_index = -1;
    float best_dist_sq = max_dist_sq;
    if (FindNearestInVoxelIndex(target,
                                target_index,
                                Eigen::Vector3f(p_aligned.x(), p_aligned.y(), p_aligned.z()),
                                max_correspondence_dist,
                                max_dist_sq,
                                best_index,
                                best_dist_sq))
    {
      ++inlier_count;
    }
  }

  return inlier_count;
}

inline bool EstimateRigidTransformSvd(const std::vector<Eigen::Vector3f> &source,
                                      const std::vector<Eigen::Vector3f> &target,
                                      Eigen::Matrix4f &transform)
{
  if (source.size() < 6 || source.size() != target.size()) return false;

  Eigen::Vector3f source_center = Eigen::Vector3f::Zero();
  Eigen::Vector3f target_center = Eigen::Vector3f::Zero();
  for (size_t i = 0; i < source.size(); ++i)
  {
    source_center += source[i];
    target_center += target[i];
  }
  source_center /= static_cast<float>(source.size());
  target_center /= static_cast<float>(target.size());

  Eigen::Matrix3f H = Eigen::Matrix3f::Zero();
  for (size_t i = 0; i < source.size(); ++i)
  {
    H += (source[i] - source_center) * (target[i] - target_center).transpose();
  }

  Eigen::JacobiSVD<Eigen::Matrix3f> svd(H, Eigen::ComputeFullU | Eigen::ComputeFullV);
  Eigen::Matrix3f U = svd.matrixU();
  Eigen::Matrix3f V = svd.matrixV();
  Eigen::Matrix3f R = V * U.transpose();
  if (R.determinant() < 0.0f)
  {
    V.col(2) *= -1.0f;
    R = V * U.transpose();
  }

  const Eigen::Vector3f t = target_center - R * source_center;
  transform = Eigen::Matrix4f::Identity();
  transform.block<3, 3>(0, 0) = R;
  transform.block<3, 1>(0, 3) = t;
  return transform.allFinite();
}

inline bool EstimatePointToPointIcpSafe(const PointCloudXYZI::Ptr &source,
                                        const PointCloudXYZI::Ptr &target,
                                        const double max_correspondence_dist,
                                        const int max_iterations,
                                        Eigen::Matrix4f &source_to_target,
                                        int &inlier_count,
                                        double &fitness_score)
{
  if (!source || !target || source->size() < 20 || target->size() < 20) return false;

  const IcpVoxelIndex target_index = BuildIcpVoxelIndex(target, max_correspondence_dist);
  if (target_index.empty()) return false;

  source_to_target = Eigen::Matrix4f::Identity();
  const float max_dist_sq = static_cast<float>(max_correspondence_dist * max_correspondence_dist);
  const int iterations = std::max(1, max_iterations);
  const size_t max_correspondences = 3000;
  const size_t stride = std::max<size_t>(1, source->size() / max_correspondences);

  std::vector<int> indices(1);
  std::vector<float> distances(1);
  double last_fitness = std::numeric_limits<double>::infinity();
  int last_inliers = 0;

  for (int iter = 0; iter < iterations; ++iter)
  {
    std::vector<Eigen::Vector3f> src_corr;
    std::vector<Eigen::Vector3f> tgt_corr;
    src_corr.reserve(std::min(source->size(), max_correspondences));
    tgt_corr.reserve(std::min(source->size(), max_correspondences));

    double sq_error_sum = 0.0;
    for (size_t i = 0; i < source->size(); i += stride)
    {
      const auto &point = source->points[i];
      Eigen::Vector4f p(point.x, point.y, point.z, 1.0f);
      Eigen::Vector4f p_aligned = source_to_target * p;
      if (!p_aligned.allFinite()) continue;

      int best_index = -1;
      float best_dist_sq = max_dist_sq;
      if (FindNearestInVoxelIndex(target,
                                  target_index,
                                  Eigen::Vector3f(p_aligned.x(), p_aligned.y(), p_aligned.z()),
                                  max_correspondence_dist,
                                  max_dist_sq,
                                  best_index,
                                  best_dist_sq))
      {
        const auto &target_point = target->points[best_index];
        src_corr.emplace_back(p_aligned.x(), p_aligned.y(), p_aligned.z());
        tgt_corr.emplace_back(target_point.x, target_point.y, target_point.z);
        sq_error_sum += static_cast<double>(best_dist_sq);
      }
    }

    if (src_corr.size() < 6) return false;

    Eigen::Matrix4f delta = Eigen::Matrix4f::Identity();
    if (!EstimateRigidTransformSvd(src_corr, tgt_corr, delta)) return false;

    source_to_target = delta * source_to_target;
    if (!source_to_target.allFinite()) return false;

    last_inliers = static_cast<int>(src_corr.size());
    last_fitness = sq_error_sum / static_cast<double>(src_corr.size());

    const Eigen::Matrix3f dR = delta.block<3, 3>(0, 0);
    const Eigen::AngleAxisf daa(dR);
    const float dt = delta.block<3, 1>(0, 3).norm();
    if (std::abs(last_fitness - fitness_score) < 1e-7 &&
        dt < 1e-4f && std::abs(daa.angle()) < 1e-4f)
    {
      break;
    }
    fitness_score = last_fitness;
  }

  inlier_count = CountAlignedInliers(source, target, source_to_target, max_correspondence_dist);
  fitness_score = last_fitness;
  return last_inliers >= 6 && std::isfinite(fitness_score);
}

inline bool EstimateLoopRelativePoseWithIcp(const PointCloudXYZI::Ptr &matched_cloud_world,
                                            const PointCloudXYZI::Ptr &current_cloud_world,
                                            const Eigen::Isometry3d &T_from,
                                            const Eigen::Isometry3d &T_to,
                                            const ORB_SLAM3::PoseGraphOptimizerConfig &config,
                                            Eigen::Isometry3d &relative_pose,
                                            int &inlier_count,
                                            double &fitness_score)
{
  if (!matched_cloud_world || !current_cloud_world ||
      matched_cloud_world->empty() || current_cloud_world->empty())
  {
    return false;
  }

  const float leaf_size = 0.3f;
  PointCloudXYZI::Ptr matched_ds = DownsampleFinitePointCloudSimple(matched_cloud_world, leaf_size);
  PointCloudXYZI::Ptr current_ds = DownsampleFinitePointCloudSimple(current_cloud_world, leaf_size);

  if (matched_ds->size() < 20 || current_ds->size() < 20)
  {
    return false;
  }

  const double max_corr_dist =
      std::max(0.1, config.loop_closure.scan_context.icp_max_correspondence_dist);

  Eigen::Matrix4f current_to_matched = Eigen::Matrix4f::Identity();
  if (!EstimatePointToPointIcpSafe(current_ds,
                                   matched_ds,
                                   max_corr_dist,
                                   config.loop_closure.scan_context.icp_max_iterations,
                                   current_to_matched,
                                   inlier_count,
                                   fitness_score))
  {
    return false;
  }

  const double max_fitness = max_corr_dist * max_corr_dist;
  if (fitness_score > max_fitness)
  {
    return false;
  }

  if (inlier_count < config.loop_closure.scan_context.min_inliers_icp)
  {
    return false;
  }

  Eigen::Isometry3d world_correction = Eigen::Isometry3d::Identity();
  world_correction.matrix() = current_to_matched.cast<double>();

  Eigen::Isometry3d T_to_corrected = world_correction * T_to;
  relative_pose = T_from.inverse() * T_to_corrected;
  return true;
}

inline PointCloudXYZI::Ptr CopyFinitePointCloud(const PointCloudXYZI::Ptr &cloud)
{
  PointCloudXYZI::Ptr finite_cloud(new PointCloudXYZI());
  if (!cloud) return finite_cloud;

  finite_cloud->reserve(cloud->size());
  for (const auto &point : cloud->points)
  {
    if (std::isfinite(point.x) &&
        std::isfinite(point.y) &&
        std::isfinite(point.z) &&
        std::isfinite(point.intensity))
    {
      finite_cloud->push_back(point);
    }
  }
  finite_cloud->width = static_cast<uint32_t>(finite_cloud->size());
  finite_cloud->height = 1;
  finite_cloud->is_dense = true;
  return finite_cloud;
}

inline void MergeDownCamWorldMapInto(PointCloudXYZI::Ptr &pcl_w_wait_pub,
                                     PointCloudXYZI::Ptr &down_cam_world_map,
                                     std::mutex &mtx_down_cam)
{
  std::lock_guard<std::mutex> lock(mtx_down_cam);
  if (down_cam_world_map && !down_cam_world_map->empty())
  {
    *pcl_w_wait_pub += *down_cam_world_map;
    // Clear merged points to avoid unbounded accumulation of memory.
    down_cam_world_map->clear();
  }
}

inline Eigen::Vector3d LlaToEcef(const double lat_deg, const double lon_deg, const double alt)
{
  const double lat = lat_deg * kDegToRad;
  const double lon = lon_deg * kDegToRad;
  const double sin_lat = std::sin(lat);
  const double cos_lat = std::cos(lat);
  const double sin_lon = std::sin(lon);
  const double cos_lon = std::cos(lon);
  const double N = kWgs84A / std::sqrt(1.0 - kWgs84E2 * sin_lat * sin_lat);

  return Eigen::Vector3d((N + alt) * cos_lat * cos_lon,
                         (N + alt) * cos_lat * sin_lon,
                         (N * (1.0 - kWgs84E2) + alt) * sin_lat);
}

inline Eigen::Vector3d LlaToEnu(const double lat_deg,
                                const double lon_deg,
                                const double alt,
                                const double origin_lat_deg,
                                const double origin_lon_deg,
                                const double origin_alt)
{
  const Eigen::Vector3d ecef = LlaToEcef(lat_deg, lon_deg, alt);
  const Eigen::Vector3d origin = LlaToEcef(origin_lat_deg, origin_lon_deg, origin_alt);
  const Eigen::Vector3d d = ecef - origin;

  const double lat0 = origin_lat_deg * kDegToRad;
  const double lon0 = origin_lon_deg * kDegToRad;
  const double sin_lat = std::sin(lat0);
  const double cos_lat = std::cos(lat0);
  const double sin_lon = std::sin(lon0);
  const double cos_lon = std::cos(lon0);

  Eigen::Matrix3d R;
  R << -sin_lon, cos_lon, 0.0,
       -sin_lat * cos_lon, -sin_lat * sin_lon, cos_lat,
        cos_lat * cos_lon,  cos_lat * sin_lon, sin_lat;
  return R * d;
}
} // namespace

LIVMapper::LIVMapper(rclcpp::Node::SharedPtr &nh)
    : node_(nh),
      extT(0, 0, 0),
      extR(M3D::Identity())
{
  extrinT.assign(3, 0.0);
  extrinR.assign(9, 0.0);
  cameraextrinT.assign(3, 0.0);
  cameraextrinR.assign(9, 0.0);

  p_pre.reset(new Preprocess());
  p_imu.reset(new ImuProcess());
  tf_broadcaster_ = std::make_shared<tf2_ros::TransformBroadcaster>(node_);

  readParameters(nh);
  VoxelMapConfig voxel_config;
  loadVoxelConfig(nh, voxel_config);

  visual_sub_map.reset(new PointCloudXYZI());
  feats_undistort.reset(new PointCloudXYZI());
  feats_down_body.reset(new PointCloudXYZI());
  feats_down_world.reset(new PointCloudXYZI());
  pcl_w_wait_pub.reset(new PointCloudXYZI());
  pcl_wait_pub.reset(new PointCloudXYZI());
  pcl_wait_save.reset(new PointCloudXYZRGB());
  pcl_wait_save_intensity.reset(new PointCloudXYZI());
  down_cam_world_map.reset(new PointCloudXYZI());
  voxelmap_manager.reset(new VoxelMapManager(voxel_config, voxel_map));
  esdf_map_publisher.reset(new ESDFMapPublisher(nh));
  vio_manager.reset(new VIOManager());
  root_dir = ROOT_DIR;
  initializeFiles();
  initializeComponents();
  path.header.stamp = node_->now();
  path.header.frame_id = "camera_init";
}

LIVMapper::~LIVMapper()
{
  StopLoopClosureThread();

  for (auto *kf : pose_graph_keyframes)
  {
    delete kf;
  }
  pose_graph_keyframes.clear();
  pose_graph_keyframe_clouds.clear();
  pose_graph_raw_keyframe_poses.clear();
}

void LIVMapper::readParameters(rclcpp::Node::SharedPtr &nh)
{
  ros2_param::param(nh, "common/lid_topic", lid_topic, "/livox/lidar");
  ros2_param::param(nh, "common/imu_topic", imu_topic, "/livox/imu");
  ros2_param::param(nh, "common/ros_driver_bug_fix", ros_driver_fix_en, false);
  ros2_param::param(nh, "common/img_en", img_en, 1);
  ros2_param::param(nh, "common/lidar_en", lidar_en, 1);
  ros2_param::param(nh, "common/img_topic", img_topic, "/left_camera/image");

  ros2_param::param(nh, "vio/normal_en", normal_en, true);
  ros2_param::param(nh, "vio/inverse_composition_en", inverse_composition_en, false);
  ros2_param::param(nh, "vio/max_iterations", max_iterations, 5);
  ros2_param::param(nh, "vio/img_point_cov", IMG_POINT_COV, 100);
  ros2_param::param(nh, "vio/raycast_en", raycast_en, false);
  ros2_param::param(nh, "vio/exposure_estimate_en", exposure_estimate_en, true);
  ros2_param::param(nh, "vio/inv_expo_cov", inv_expo_cov, 0.2);
  ros2_param::param(nh, "vio/grid_size", grid_size, 5);
  ros2_param::param(nh, "vio/grid_n_height", grid_n_height, 17);
  ros2_param::param(nh, "vio/patch_pyrimid_level", patch_pyrimid_level, 3);
  ros2_param::param(nh, "vio/patch_size", patch_size, 8);
  ros2_param::param(nh, "vio/outlier_threshold", outlier_threshold, 1000);

  // Per-voxel VisualPoint generation limiter
  ros2_param::param(nh, "vio/voxel_gen_en", voxel_gen_en, voxel_gen_en);
  ros2_param::param(nh, "vio/voxel_gen_window_frames", voxel_gen_window_frames, voxel_gen_window_frames);
  ros2_param::param(nh, "vio/voxel_gen_max_count", voxel_gen_max_count, voxel_gen_max_count);
  ros2_param::param(nh, "vio/voxel_gen_cooldown_frames", voxel_gen_cooldown_frames, voxel_gen_cooldown_frames);
  ros2_param::param(nh, "vio/voxel_gen_max_points_per_voxel", voxel_gen_max_points_per_voxel, voxel_gen_max_points_per_voxel);
  ros2_param::param(nh, "vio/voxel_gen_max_new_points_per_frame", voxel_gen_max_new_points_per_frame, voxel_gen_max_new_points_per_frame);
  ros2_param::param(nh, "vio/voxel_gen_min_shi_tomasi", voxel_gen_min_shi_tomasi, voxel_gen_min_shi_tomasi);
  ros2_param::param(nh, "vio/voxel_gen_motion_trans_thresh", voxel_gen_motion_trans_thresh, voxel_gen_motion_trans_thresh);
  ros2_param::param(nh, "vio/voxel_gen_motion_rot_deg_thresh", voxel_gen_motion_rot_deg_thresh, voxel_gen_motion_rot_deg_thresh);
  // LRU sizes
  ros2_param::param(nh, "lio/lru_size", lio_lru_size, lio_lru_size);
  ros2_param::param(nh, "vio/feat_lru_size", vio_feat_lru_size, vio_feat_lru_size);

  ros2_param::param(nh, "vio/visual_en", visual_en, visual_en);
  ros2_param::param(nh, "vio/vg_min_tracked", vg_min_tracked, vg_min_tracked);
  ros2_param::param(nh, "vio/vg_min_inlier_ratio", vg_min_inlier_ratio, vg_min_inlier_ratio);
  ros2_param::param(nh, "vio/vg_max_mean_error", vg_max_mean_error, vg_max_mean_error);
  ros2_param::param(nh, "vio/vg_min_contrast", vg_min_contrast, vg_min_contrast);
  ros2_param::param(nh, "vio/vg_min_lap_var", vg_min_lap_var, vg_min_lap_var);
  ros2_param::param(nh, "vio/vg_min_brightness", vg_min_brightness, vg_min_brightness);
  ros2_param::param(nh, "vio/vg_max_brightness", vg_max_brightness, vg_max_brightness);
  ros2_param::param(nh, "vio/vg_degraded_visual_weight", vg_degraded_visual_weight, 0.1);

  ros2_param::param(nh, "time_offset/exposure_time_init", exposure_time_init, 0.0);
  ros2_param::param(nh, "time_offset/img_time_offset", img_time_offset, 0.0);
  ros2_param::param(nh, "time_offset/imu_time_offset", imu_time_offset, 0.0);
  ros2_param::param(nh, "time_offset/lidar_time_offset", lidar_time_offset, 0.0);
  ros2_param::param(nh, "uav/imu_rate_odom", imu_prop_enable, false);
  ros2_param::param(nh, "uav/gravity_align_en", gravity_align_en, false);

  ros2_param::param(nh, "evo/seq_name", seq_name, "01");
  ros2_param::param(nh, "evo/pose_output_en", pose_output_en, false);
  ros2_param::param(nh, "imu/gyr_cov", gyr_cov, 1.0);
  ros2_param::param(nh, "imu/acc_cov", acc_cov, 1.0);
  ros2_param::param(nh, "imu/imu_int_frame", imu_int_frame, 3);
  ros2_param::param(nh, "imu/imu_en", imu_en, false);
  ros2_param::param(nh, "imu/gravity_est_en", gravity_est_en, true);
  ros2_param::param(nh, "imu/ba_bg_est_en", ba_bg_est_en, true);

  ros2_param::param(nh, "preprocess/blind", p_pre->blind, 0.01);
  ros2_param::param(nh, "preprocess/filter_size_surf", filter_size_surf_min, 0.5);
  ros2_param::param(nh, "preprocess/hilti_en", hilti_en, false);
  ros2_param::param(nh, "preprocess/lidar_type", p_pre->lidar_type, AVIA);
  ros2_param::param(nh, "preprocess/scan_line", p_pre->N_SCANS, 6);
  ros2_param::param(nh, "preprocess/point_filter_num", p_pre->point_filter_num, 3);
  ros2_param::param(nh, "preprocess/feature_extract_enabled", p_pre->feature_enabled, false);

  ros2_param::param(nh, "pcd_save/interval", pcd_save_interval, -1);
  ros2_param::param(nh, "pcd_save/pcd_save_en", pcd_save_en, false);
  ros2_param::param(nh, "pcd_save/colmap_output_en", colmap_output_en, false);
  ros2_param::param(nh, "pcd_save/filter_size_pcd", filter_size_pcd, 0.5);
  ros2_param::param(nh, "extrin_calib/extrinsic_T", extrinT, vector<double>());
  ros2_param::param(nh, "extrin_calib/extrinsic_R", extrinR, vector<double>());
  ros2_param::param(nh, "extrin_calib/Pcl", cameraextrinT, vector<double>());
  ros2_param::param(nh, "extrin_calib/Rcl", cameraextrinR, vector<double>());
  ros2_param::param(nh, "debug/plot_time", plot_time, -10);
  ros2_param::param(nh, "debug/frame_cnt", frame_cnt, 6);

  ros2_param::param(nh, "publish/blind_rgb_points", blind_rgb_points, 0.01);
  ros2_param::param(nh, "publish/pub_scan_num", pub_scan_num, 1);
  ros2_param::param(nh, "publish/pub_effect_point_en", pub_effect_point_en, false);
  ros2_param::param(nh, "publish/dense_map_en", dense_map_en, false);

  // Down-looking camera fused point cloud topic (world/map frame)
  ros2_param::param(nh, "down_cam/en", down_cam_fusion_en, down_cam_fusion_en);
  ros2_param::param(nh, "down_cam/point_cloud_topic", down_cam_pcl_topic, std::string("/down_cam/point_cloud"));

  // Keyframe thresholds (configurable via YAML under 'keyframe')
  ros2_param::param(nh, "keyframe/time_thresh", keyframe_time_thresh, keyframe_time_thresh);
  ros2_param::param(nh, "keyframe/distance_thresh", keyframe_distance_thresh, keyframe_distance_thresh);
  ros2_param::param(nh, "keyframe/rotation_deg_thresh", keyframe_rotation_deg_thresh, keyframe_rotation_deg_thresh);

  p_pre->blind_sqr = p_pre->blind * p_pre->blind;

  // Backward-compatible namespace alias:
  // if YAML uses "optimizer", mirror it to "pose_graph_optimizer" for existing reads.
  // ROS2 migration note: ROS1 XML-RPC subtree mirroring from "optimizer" to
  // "pose_graph_optimizer" has no direct rclcpp equivalent. The ROS2 launch/YAML
  // files should set pose_graph_optimizer.* parameters directly.

  // ===== Pose Graph Optimizer Configuration =====
  // General settings
  ros2_param::param(nh, "pose_graph_optimizer/en", pose_graph_config.en, pose_graph_config.en);
  ros2_param::param(nh, "pose_graph_optimizer/verbose", pose_graph_config.verbose, pose_graph_config.verbose);
  ros2_param::param(nh, "pose_graph_optimizer/max_iterations", pose_graph_config.max_iterations, pose_graph_config.max_iterations);
  ros2_param::param(nh, "pose_graph_optimizer/min_constraints_to_optimize", pose_graph_config.min_constraints_to_optimize, pose_graph_config.min_constraints_to_optimize);
  ros2_param::param(nh, "pose_graph_optimizer/use_robust_kernels", pose_graph_config.use_robust_kernels, pose_graph_config.use_robust_kernels);

  // Loop Closure Settings
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/en", pose_graph_config.loop_closure.en, pose_graph_config.loop_closure.en);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/backend", pose_graph_config.loop_closure.backend, pose_graph_config.loop_closure.backend);

  // ORB Loop Detection
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/orb/en", pose_graph_config.loop_closure.orb.en, pose_graph_config.loop_closure.orb.en);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/orb/vocab_file", pose_graph_config.loop_closure.orb.vocab_file, pose_graph_config.loop_closure.orb.vocab_file);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/orb/nfeatures", pose_graph_config.loop_closure.orb.nfeatures, pose_graph_config.loop_closure.orb.nfeatures);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/orb/min_bow_score", pose_graph_config.loop_closure.orb.min_bow_score, pose_graph_config.loop_closure.orb.min_bow_score);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/orb/min_match_count", pose_graph_config.loop_closure.orb.min_match_count, pose_graph_config.loop_closure.orb.min_match_count);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/orb/min_inliers", pose_graph_config.loop_closure.orb.min_inliers, pose_graph_config.loop_closure.orb.min_inliers);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/orb/min_kf_separation", pose_graph_config.loop_closure.orb.min_kf_separation, pose_graph_config.loop_closure.orb.min_kf_separation);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/orb/ransac_reproj_th", pose_graph_config.loop_closure.orb.ransac_reproj_th, pose_graph_config.loop_closure.orb.ransac_reproj_th);

  // Scan Context Loop Detection
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/en", pose_graph_config.loop_closure.scan_context.en, pose_graph_config.loop_closure.scan_context.en);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/num_rings", pose_graph_config.loop_closure.scan_context.num_rings, pose_graph_config.loop_closure.scan_context.num_rings);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/num_sectors", pose_graph_config.loop_closure.scan_context.num_sectors, pose_graph_config.loop_closure.scan_context.num_sectors);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/max_range", pose_graph_config.loop_closure.scan_context.max_range, pose_graph_config.loop_closure.scan_context.max_range);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/num_candidates", pose_graph_config.loop_closure.scan_context.num_candidates, pose_graph_config.loop_closure.scan_context.num_candidates);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/pc_score_threshold", pose_graph_config.loop_closure.scan_context.pc_score_threshold, pose_graph_config.loop_closure.scan_context.pc_score_threshold);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/min_scan_separation", pose_graph_config.loop_closure.scan_context.min_scan_separation, pose_graph_config.loop_closure.scan_context.min_scan_separation);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/min_inliers_icp", pose_graph_config.loop_closure.scan_context.min_inliers_icp, pose_graph_config.loop_closure.scan_context.min_inliers_icp);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/icp_max_correspondence_dist", pose_graph_config.loop_closure.scan_context.icp_max_correspondence_dist, pose_graph_config.loop_closure.scan_context.icp_max_correspondence_dist);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/scan_context/icp_max_iterations", pose_graph_config.loop_closure.scan_context.icp_max_iterations, pose_graph_config.loop_closure.scan_context.icp_max_iterations);

  // Loop closure constraints
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/rotation_information_scale", pose_graph_config.loop_closure.rotation_information_scale, pose_graph_config.loop_closure.rotation_information_scale);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/translation_information_scale", pose_graph_config.loop_closure.translation_information_scale, pose_graph_config.loop_closure.translation_information_scale);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/outlier_threshold", pose_graph_config.loop_closure.outlier_threshold, pose_graph_config.loop_closure.outlier_threshold);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/rotation_weight", pose_graph_config.loop_closure.rotation_weight, pose_graph_config.loop_closure.rotation_weight);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/translation_weight", pose_graph_config.loop_closure.translation_weight, pose_graph_config.loop_closure.translation_weight);

  // GNSS Settings
  ros2_param::param(nh, "pose_graph_optimizer/gnss/en", pose_graph_config.gnss.en, pose_graph_config.gnss.en);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/min_signal_quality", pose_graph_config.gnss.min_signal_quality, pose_graph_config.gnss.min_signal_quality);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/min_satellites", pose_graph_config.gnss.min_satellites, pose_graph_config.gnss.min_satellites);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/max_dilution_of_precision", pose_graph_config.gnss.max_dilution_of_precision, pose_graph_config.gnss.max_dilution_of_precision);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/information_scale", pose_graph_config.gnss.information_scale, pose_graph_config.gnss.information_scale);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/outlier_threshold", pose_graph_config.gnss.outlier_threshold, pose_graph_config.gnss.outlier_threshold);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/use_covariance", pose_graph_config.gnss.use_covariance, pose_graph_config.gnss.use_covariance);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/quality_weighting", pose_graph_config.gnss.quality_weighting, pose_graph_config.gnss.quality_weighting);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/min_position_update_distance", pose_graph_config.gnss.min_position_update_distance, pose_graph_config.gnss.min_position_update_distance);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/min_time_between_constraints", pose_graph_config.gnss.min_time_between_constraints, pose_graph_config.gnss.min_time_between_constraints);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/enable_outlier_rejection", pose_graph_config.gnss.enable_outlier_rejection, pose_graph_config.gnss.enable_outlier_rejection);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/velocity_consistency_check", pose_graph_config.gnss.velocity_consistency_check, pose_graph_config.gnss.velocity_consistency_check);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/max_position_jump", pose_graph_config.gnss.max_position_jump, pose_graph_config.gnss.max_position_jump);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/source", gnss_source, gnss_source);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/pose_topic", gnss_pose_topic, gnss_pose_topic);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/fix_topic", gnss_fix_topic, gnss_fix_topic);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/anomaly_topic", gnss_anomaly_topic, gnss_anomaly_topic);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/raw_anomaly_topic", gnss_raw_anomaly_topic, gnss_raw_anomaly_topic);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/max_time_diff", gnss_max_time_diff, gnss_max_time_diff);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/use_monitor_gate", use_gnss_monitor_gate, use_gnss_monitor_gate);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/use_raw_gate", use_gnss_raw_gate, use_gnss_raw_gate);
  ros2_param::param(nh, "pose_graph_optimizer/gnss/monitor_stale_timeout", gnss_monitor_stale_timeout, gnss_monitor_stale_timeout);

  // Adjacent odometry chain settings
  ros2_param::param(nh, "pose_graph_optimizer/odometry/en", pose_graph_config.odometry.en, pose_graph_config.odometry.en);
  ros2_param::param(nh, "pose_graph_optimizer/odometry/rotation_information_scale", pose_graph_config.odometry.rotation_information_scale, pose_graph_config.odometry.rotation_information_scale);
  ros2_param::param(nh, "pose_graph_optimizer/odometry/translation_information_scale", pose_graph_config.odometry.translation_information_scale, pose_graph_config.odometry.translation_information_scale);

  // Incremental Optimization
  ros2_param::param(nh, "pose_graph_optimizer/incremental/en", pose_graph_config.incremental.en, pose_graph_config.incremental.en);
  ros2_param::param(nh, "pose_graph_optimizer/incremental/only_optimize_recent", pose_graph_config.incremental.only_optimize_recent, pose_graph_config.incremental.only_optimize_recent);
  ros2_param::param(nh, "pose_graph_optimizer/incremental/recent_keyframe_window", pose_graph_config.incremental.recent_keyframe_window, pose_graph_config.incremental.recent_keyframe_window);

  // Pose graph -> ESKF low-rate feedback
  ros2_param::param(nh, "pose_graph_optimizer/ekf_feedback/en", pose_graph_feedback_en, pose_graph_feedback_en);
  ros2_param::param(nh, "pose_graph_optimizer/ekf_feedback/position_sigma", pose_graph_feedback_pos_sigma, pose_graph_feedback_pos_sigma);
  ros2_param::param(nh, "pose_graph_optimizer/ekf_feedback/rotation_sigma_deg", pose_graph_feedback_rot_sigma_deg, pose_graph_feedback_rot_sigma_deg);
  ros2_param::param(nh, "pose_graph_optimizer/ekf_feedback/max_position_residual", pose_graph_feedback_max_pos_residual, pose_graph_feedback_max_pos_residual);
  ros2_param::param(nh, "pose_graph_optimizer/ekf_feedback/max_rotation_residual_deg", pose_graph_feedback_max_rot_residual_deg, pose_graph_feedback_max_rot_residual_deg);

  // Pose graph runtime logging
  ros2_param::param(nh, "pose_graph_optimizer/logging/optimizer_timing_en", pose_graph_optimizer_timing_log_en, pose_graph_optimizer_timing_log_en);
  ros2_param::param(nh, "pose_graph_optimizer/logging/loop_timing_en", pose_graph_loop_timing_log_en, pose_graph_loop_timing_log_en);
  ros2_param::param(nh, "pose_graph_optimizer/logging/keyframe_count_en", pose_graph_keyframe_count_log_en, pose_graph_keyframe_count_log_en);

  // Async loop closure keeps ORB/ICP work off the EKF frontend thread.
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/async_en", pose_graph_loop_async_en, pose_graph_loop_async_en);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/async_queue_size", pose_graph_loop_queue_size, pose_graph_loop_queue_size);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/detect_interval", pose_graph_loop_detect_interval, pose_graph_loop_detect_interval);
  ros2_param::param(nh, "pose_graph_optimizer/loop_closure/icp_verify_en", pose_graph_loop_icp_verify_en, pose_graph_loop_icp_verify_en);
  pose_graph_loop_queue_size = std::max(1, pose_graph_loop_queue_size);
  pose_graph_loop_detect_interval = std::max(1, pose_graph_loop_detect_interval);

  // Solver Settings
  ros2_param::param(nh, "pose_graph_optimizer/solver/type", pose_graph_config.solver.type, pose_graph_config.solver.type);
  ros2_param::param(nh, "pose_graph_optimizer/solver/linear_solver", pose_graph_config.solver.linear_solver, pose_graph_config.solver.linear_solver);
  ros2_param::param(nh, "pose_graph_optimizer/solver/max_solver_time", pose_graph_config.solver.max_solver_time, pose_graph_config.solver.max_solver_time);
  ros2_param::param(nh, "pose_graph_optimizer/solver/solver_tolerance", pose_graph_config.solver.solver_tolerance, pose_graph_config.solver.solver_tolerance);

  // Relocalization Settings
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/en", pose_graph_config.relocation.en, pose_graph_config.relocation.en);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/min_tracked_features", pose_graph_config.relocation.min_tracked_features, pose_graph_config.relocation.min_tracked_features);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/loss_detection_frame_count", pose_graph_config.relocation.loss_detection_frame_count, pose_graph_config.relocation.loss_detection_frame_count);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/max_pose_velocity", pose_graph_config.relocation.max_pose_velocity, pose_graph_config.relocation.max_pose_velocity);
  
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/pc_top_candidates", pose_graph_config.relocation.pc_top_candidates, pose_graph_config.relocation.pc_top_candidates);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/bow_top_candidates", pose_graph_config.relocation.bow_top_candidates, pose_graph_config.relocation.bow_top_candidates);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/pc_score_threshold", pose_graph_config.relocation.pc_score_threshold, pose_graph_config.relocation.pc_score_threshold);
  
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/icp_max_iterations", pose_graph_config.relocation.icp_max_iterations, pose_graph_config.relocation.icp_max_iterations);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/icp_fitness_threshold", pose_graph_config.relocation.icp_fitness_threshold, pose_graph_config.relocation.icp_fitness_threshold);
  
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/pnp_min_matches", pose_graph_config.relocation.pnp_min_matches, pose_graph_config.relocation.pnp_min_matches);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/pnp_inlier_ratio_threshold", pose_graph_config.relocation.pnp_inlier_ratio_threshold, pose_graph_config.relocation.pnp_inlier_ratio_threshold);
  
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/vision_weight", pose_graph_config.relocation.vision_weight, pose_graph_config.relocation.vision_weight);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/lidar_weight", pose_graph_config.relocation.lidar_weight, pose_graph_config.relocation.lidar_weight);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/rotation_consistency_threshold", pose_graph_config.relocation.rotation_consistency_threshold, pose_graph_config.relocation.rotation_consistency_threshold);
  ros2_param::param(nh, "pose_graph_optimizer/relocalization/translation_consistency_threshold", pose_graph_config.relocation.translation_consistency_threshold, pose_graph_config.relocation.translation_consistency_threshold);

  // --- VIO logging flags (readable via rosparam / launch YAML under 'debug') ---
  bool tmp_bool = true;
  ros2_param::param(nh, "debug/log_weight", tmp_bool, tmp_bool);
  log_weight_flag = tmp_bool;
  ros2_param::param(nh, "debug/log_error", tmp_bool, tmp_bool);
  log_error_flag = tmp_bool;
  ros2_param::param(nh, "debug/log_time", tmp_bool, tmp_bool);
  log_time_flag = tmp_bool;
  tmp_bool = false;
  ros2_param::param(nh, "debug/log_feat_voxel_eviction", tmp_bool, tmp_bool);
  log_feat_voxel_eviction_flag = tmp_bool;

  // --- Module enable/disable switches (readable via rosparam / launch YAML under 'modules') ---
  ros2_param::param(nh, "modules/loop_detection_en", loop_detection_en, loop_detection_en);
  ros2_param::param(nh, "modules/relocalization_en", relocalization_en, relocalization_en);
  ros2_param::param(nh, "modules/pose_graph_en", pose_graph_en, pose_graph_en);

  // Apply module enable/disable switches to pose graph config
  // The per-module YAML params override the internal configs
  pose_graph_config.loop_closure.orb.en = loop_detection_en && pose_graph_config.loop_closure.orb.en;
  pose_graph_config.loop_closure.scan_context.en = loop_detection_en && pose_graph_config.loop_closure.scan_context.en;
  pose_graph_config.relocation.en = relocalization_en && pose_graph_config.relocation.en;

  RCLCPP_INFO(node_->get_logger(), "[LIVMapper] Module switches: pose_graph=%d, loop_detection=%d, relocalization=%d",
              static_cast<int>(pose_graph_en),
              static_cast<int>(loop_detection_en),
              static_cast<int>(relocalization_en));
}

void LIVMapper::initializeComponents() 
{
  downSizeFilterSurf.setLeafSize(filter_size_surf_min, filter_size_surf_min, filter_size_surf_min);
  extT << VEC_FROM_ARRAY(extrinT);
  extR << MAT_FROM_ARRAY(extrinR);

  voxelmap_manager->extT_ << VEC_FROM_ARRAY(extrinT);
  voxelmap_manager->extR_ << MAT_FROM_ARRAY(extrinR);

  if (!img_en) {
    vio_manager->cam = new vk::PinholeCamera(640, 480, 1.0, 300.0, 300.0, 320.0, 240.0);
    RCLCPP_WARN(node_->get_logger(),
                "[LIVMapper] img_en=false: using validation-only dummy camera for LIO-only internal initialization; visual fusion is disabled.");
  } else if (!vk::camera_loader::loadFromRosNs(node_, "parameter_blackboard", vio_manager->cam) &&
      !vk::camera_loader::loadFromRosNs(node_, "", vio_manager->cam) &&
      !vk::camera_loader::loadFromRosNs(node_, "laserMapping", vio_manager->cam)) {
    throw std::runtime_error("Camera model not correctly specified.");
  }

  vio_manager->grid_size = grid_size;
  vio_manager->patch_size = patch_size;
  vio_manager->outlier_threshold = outlier_threshold;
  vio_manager->visual_en = visual_en;  // 设置视觉检测功能开关
  vio_manager->setVisualDegradationParams(vg_min_tracked, vg_min_inlier_ratio, vg_max_mean_error,
                                         vg_min_contrast, vg_min_lap_var, vg_min_brightness, vg_max_brightness);
  vio_manager->setDegradedVisualWeight(vg_degraded_visual_weight);
  vio_manager->setVoxelGenEnabled(voxel_gen_en);
  vio_manager->setVoxelGenLimiter(voxel_gen_window_frames, voxel_gen_max_count, voxel_gen_cooldown_frames,
                                  voxel_gen_max_points_per_voxel, voxel_gen_max_new_points_per_frame,
                                  voxel_gen_min_shi_tomasi);
  vio_manager->setVoxelGenMotionGate(voxel_gen_motion_trans_thresh, voxel_gen_motion_rot_deg_thresh);
  // apply LRU size settings
  if (voxelmap_manager) voxelmap_manager->lru_size_ = static_cast<size_t>(lio_lru_size);
  if (vio_manager) vio_manager->feat_lru_size_ = static_cast<size_t>(vio_feat_lru_size);
  // Apply logging flags read earlier from ROS params
  vio_manager->set_log_weight(log_weight_flag);
  vio_manager->set_log_error(log_error_flag);
  vio_manager->set_log_time(log_time_flag);
  vio_manager->set_log_feat_voxel_eviction(log_feat_voxel_eviction_flag);
  // apply LIO logging flag to voxel map manager as well
  if (voxelmap_manager) voxelmap_manager->set_log_time(log_time_flag);
  vio_manager->setImuToLidarExtrinsic(extT, extR);
  vio_manager->setLidarToCameraExtrinsic(cameraextrinR, cameraextrinT);
  vio_manager->state = &_state;
  vio_manager->state_propagat = &state_propagat;
  vio_manager->max_iterations = max_iterations;
  vio_manager->img_point_cov = IMG_POINT_COV;
  vio_manager->normal_en = normal_en;
  vio_manager->inverse_composition_en = inverse_composition_en;
  vio_manager->raycast_en = raycast_en;
  vio_manager->grid_n_width = grid_n_width;
  vio_manager->grid_n_height = grid_n_height;
  vio_manager->patch_pyrimid_level = patch_pyrimid_level;
  vio_manager->exposure_estimate_en = exposure_estimate_en;
  vio_manager->colmap_output_en = colmap_output_en;
  vio_manager->initializeVIO();

  p_imu->set_extrinsic(extT, extR);
  p_imu->set_gyr_cov_scale(V3D(gyr_cov, gyr_cov, gyr_cov));
  p_imu->set_acc_cov_scale(V3D(acc_cov, acc_cov, acc_cov));
  p_imu->set_inv_expo_cov(inv_expo_cov);
  p_imu->set_gyr_bias_cov(V3D(0.0001, 0.0001, 0.0001));
  p_imu->set_acc_bias_cov(V3D(0.0001, 0.0001, 0.0001));
  p_imu->set_imu_init_frame_num(imu_int_frame);

  if (!imu_en) p_imu->disable_imu();
  if (!gravity_est_en) p_imu->disable_gravity_est();
  if (!ba_bg_est_en) p_imu->disable_bias_est();
  if (!exposure_estimate_en) p_imu->disable_exposure_est();

  // Pose graph modules (minimal runtime integration)
  // Check both pose_graph_config.en and the module enable/disable switch
  if (pose_graph_config.en && pose_graph_en)
  {
    ORB_SLAM3::PoseGraphOptimizer::Config cfg;
    cfg.max_iterations = pose_graph_config.max_iterations;
    cfg.verbose = pose_graph_config.verbose;
    cfg.timing_log_en = pose_graph_optimizer_timing_log_en;
    cfg.use_robust_kernels = pose_graph_config.use_robust_kernels;
    cfg.min_constraints_to_optimize = pose_graph_config.min_constraints_to_optimize;
    cfg.incremental_keyframe_window = pose_graph_config.incremental.recent_keyframe_window;
    cfg.gnss_information_scale = static_cast<float>(pose_graph_config.gnss.information_scale);
    cfg.gnss_outlier_threshold = static_cast<float>(pose_graph_config.gnss.outlier_threshold);
    cfg.loop_rotation_scale = static_cast<float>(pose_graph_config.loop_closure.rotation_information_scale);
    cfg.loop_translation_scale = static_cast<float>(pose_graph_config.loop_closure.translation_information_scale);
    cfg.loop_huber_threshold = static_cast<float>(pose_graph_config.loop_closure.outlier_threshold);
    cfg.add_odometry_edges = pose_graph_config.odometry.en;
    cfg.odom_rotation_scale = static_cast<float>(pose_graph_config.odometry.rotation_information_scale);
    cfg.odom_translation_scale = static_cast<float>(pose_graph_config.odometry.translation_information_scale);
    pose_graph_optimizer.reset(new ORB_SLAM3::PoseGraphOptimizer(cfg));

    // Only initialize loop detection if both pose graph and loop detection are enabled
    const bool use_orb_loop = loop_detection_en && 
      pose_graph_config.loop_closure.en &&
      (pose_graph_config.loop_closure.backend == "orb" ||
       pose_graph_config.loop_closure.backend == "both") &&
      pose_graph_config.loop_closure.orb.en;

    if (use_orb_loop)
    {
      LoopDetectorParams orb_params;
      orb_params.orb_nfeatures = pose_graph_config.loop_closure.orb.nfeatures;
      orb_params.min_bow_score = static_cast<float>(pose_graph_config.loop_closure.orb.min_bow_score);
      orb_params.min_match_count = pose_graph_config.loop_closure.orb.min_match_count;
      orb_params.min_inliers = pose_graph_config.loop_closure.orb.min_inliers;
      orb_params.min_kf_separation = pose_graph_config.loop_closure.orb.min_kf_separation;
      orb_params.ransac_reproj_th = pose_graph_config.loop_closure.orb.ransac_reproj_th;
      orb_params.vocab_file = ResolveRootRelativePath(pose_graph_config.loop_closure.orb.vocab_file);
      if (!pose_graph_config.loop_closure.orb.vocab_file.empty())
      {
        RCLCPP_INFO(node_->get_logger(), "[PoseGraph] ORB vocabulary path: %s", orb_params.vocab_file.c_str());
      }
      orb_loop_detector.reset(new LoopDetector(orb_params));
      if (pose_graph_loop_async_en)
      {
        StartLoopClosureThread();
      }
    }

    RCLCPP_INFO(node_->get_logger(), "[PoseGraph] enabled=%d, orb_loop=%d, loop_detection_en=%d, relocalization_en=%d",
                static_cast<int>(pose_graph_config.en),
                static_cast<int>(orb_loop_detector != nullptr),
                static_cast<int>(loop_detection_en),
                static_cast<int>(relocalization_en));
  }
  else
  {
    RCLCPP_WARN(node_->get_logger(), "[Modules] pose_graph_en=%d, loop_detection_en=%d, relocalization_en=%d",
                static_cast<int>(pose_graph_en),
                static_cast<int>(loop_detection_en),
                static_cast<int>(relocalization_en));
  }

  slam_mode_ = (img_en && lidar_en) ? LIVO : imu_en ? ONLY_LIO : ONLY_LO;
}

void LIVMapper::initializeFiles() 
{
  if (pcd_save_en && colmap_output_en)
  {
      const std::string folderPath = std::string(ROOT_DIR) + "/scripts/colmap_output.sh";
      
      std::string chmodCommand = "chmod +x " + folderPath;
      
      int chmodRet = system(chmodCommand.c_str());  
      if (chmodRet != 0) {
          std::cerr << "Failed to set execute permissions for the script." << std::endl;
          return;
      }

      int executionRet = system(folderPath.c_str());
      if (executionRet != 0) {
          std::cerr << "Failed to execute the script." << std::endl;
          return;
      }
  }
  if(colmap_output_en) fout_points.open(std::string(ROOT_DIR) + "Log/Colmap/sparse/0/points3D.txt", std::ios::out);
  if(pcd_save_interval > 0) fout_pcd_pos.open(std::string(ROOT_DIR) + "Log/PCD/scans_pos.json", std::ios::out);
  fout_pre.open(DEBUG_FILE_DIR("mat_pre.txt"), std::ios::out);
  fout_out.open(DEBUG_FILE_DIR("mat_out.txt"), std::ios::out);
}

void LIVMapper::initializeSubscribersAndPublishers(rclcpp::Node::SharedPtr &nh, image_transport::ImageTransport &it) 
{
  auto lidar_qos = rclcpp::QoS(rclcpp::KeepLast(20)).best_effort().durability_volatile();
  auto imu_qos = rclcpp::QoS(rclcpp::KeepLast(1000)).best_effort().durability_volatile();
  auto image_qos = rclcpp::QoS(rclcpp::KeepLast(5)).best_effort().durability_volatile();
  auto gnss_fix_qos = rclcpp::SensorDataQoS();

  sub_pcl = p_pre->lidar_type == AVIA ?
            std::static_pointer_cast<rclcpp::SubscriptionBase>(
              nh->create_subscription<livox_ros_driver2::msg::CustomMsg>(
                lid_topic, lidar_qos, std::bind(&LIVMapper::livox_pcl_cbk, this, std::placeholders::_1))) :
            std::static_pointer_cast<rclcpp::SubscriptionBase>(
              nh->create_subscription<sensor_msgs::msg::PointCloud2>(
                lid_topic, lidar_qos, std::bind(&LIVMapper::standard_pcl_cbk, this, std::placeholders::_1)));
  sub_imu = nh->create_subscription<sensor_msgs::msg::Imu>(
      imu_topic, imu_qos, std::bind(&LIVMapper::imu_cbk, this, std::placeholders::_1));
  sub_img = nh->create_subscription<sensor_msgs::msg::Image>(
      img_topic, image_qos, std::bind(&LIVMapper::img_cbk, this, std::placeholders::_1));
  // Subscribe down-looking stereo point cloud only when explicitly enabled.
  if (down_cam_fusion_en)
  {
    sub_down_cam_pcl = nh->create_subscription<sensor_msgs::msg::PointCloud2>(
        down_cam_pcl_topic, 50, std::bind(&LIVMapper::down_cam_pcl_cbk, this, std::placeholders::_1));
    RCLCPP_INFO(node_->get_logger(), "[DownCam] point cloud fusion enabled: topic=%s", down_cam_pcl_topic.c_str());
  }
  if (pose_graph_en && pose_graph_config.en && pose_graph_config.gnss.en)
  {
    if (use_gnss_monitor_gate)
    {
      sub_gnss_anomaly = nh->create_subscription<std_msgs::msg::Bool>(
          gnss_anomaly_topic, 20, std::bind(&LIVMapper::gnss_anomaly_cbk, this, std::placeholders::_1));
      if (use_gnss_raw_gate)
      {
        sub_gnss_raw_anomaly = nh->create_subscription<std_msgs::msg::Bool>(
            gnss_raw_anomaly_topic, 20, std::bind(&LIVMapper::gnss_raw_anomaly_cbk, this, std::placeholders::_1));
      }
    }
    const bool use_pose = (gnss_source == "pose" || gnss_source == "both");
    const bool use_fix = (gnss_source == "fix" || gnss_source == "both");
    if (use_pose)
    {
      sub_gnss_pose = nh->create_subscription<geometry_msgs::msg::PoseStamped>(
          gnss_pose_topic, 50, std::bind(&LIVMapper::gnss_pose_cbk, this, std::placeholders::_1));
    }
    if (use_fix)
    {
      sub_gnss_fix = nh->create_subscription<sensor_msgs::msg::NavSatFix>(
          gnss_fix_topic, gnss_fix_qos, std::bind(&LIVMapper::gnss_fix_cbk, this, std::placeholders::_1));
    }
    RCLCPP_INFO(node_->get_logger(), "[PoseGraph][GNSS] source=%s, pose_topic=%s, fix_topic=%s, monitor_gate=%d, raw_gate=%d, anomaly_topic=%s, raw_topic=%s",
                gnss_source.c_str(), gnss_pose_topic.c_str(), gnss_fix_topic.c_str(),
                static_cast<int>(use_gnss_monitor_gate), static_cast<int>(use_gnss_raw_gate),
                gnss_anomaly_topic.c_str(), gnss_raw_anomaly_topic.c_str());
  }
  
  pubLaserCloudFullRes = nh->create_publisher<sensor_msgs::msg::PointCloud2>("/cloud_registered", 100);
  pubNormal = nh->create_publisher<visualization_msgs::msg::MarkerArray>("visualization_marker", 100);
  pubSubVisualMap = nh->create_publisher<sensor_msgs::msg::PointCloud2>("/cloud_visual_sub_map_before", 100);
  pubLaserCloudEffect = nh->create_publisher<sensor_msgs::msg::PointCloud2>("/cloud_effected", 100);
  pubLaserCloudMap = nh->create_publisher<sensor_msgs::msg::PointCloud2>("/Laser_map", 100);
  pubOdomAftMapped = nh->create_publisher<nav_msgs::msg::Odometry>("/aft_mapped_to_init", 10);
  pubPath = nh->create_publisher<nav_msgs::msg::Path>("/path", 10);
  plane_pub = nh->create_publisher<visualization_msgs::msg::Marker>("/planner_normal", 1);
  voxel_pub = nh->create_publisher<visualization_msgs::msg::MarkerArray>("/voxels", 1);
  pubLaserCloudDyn = nh->create_publisher<sensor_msgs::msg::PointCloud2>("/dyn_obj", 100);
  pubLaserCloudDynRmed = nh->create_publisher<sensor_msgs::msg::PointCloud2>("/dyn_obj_removed", 100);
  pubLaserCloudDynDbg = nh->create_publisher<sensor_msgs::msg::PointCloud2>("/dyn_obj_dbg_hist", 100);
  std::string slam_pose_topic;
  ros2_param::param(nh, "slam_pose_topic", slam_pose_topic, "/slam/pose");
  mavros_pose_publisher = nh->create_publisher<geometry_msgs::msg::PoseStamped>(slam_pose_topic, 10);
  pubImage = it.advertise("/rgb_img", 1);
  pubImuPropOdom = nh->create_publisher<nav_msgs::msg::Odometry>("/LIVO2/imu_propagate", 10000);
  imu_prop_timer = nh->create_wall_timer(std::chrono::milliseconds(4), std::bind(&LIVMapper::imu_prop_callback, this));
  voxelmap_manager->voxel_map_pub_= nh->create_publisher<visualization_msgs::msg::MarkerArray>("/planes", 10000);
  pubMapStatus = nh->create_publisher<std_msgs::msg::Int32MultiArray>("/map_status", 1);
  map_status_timer = nh->create_wall_timer(std::chrono::seconds(1), std::bind(&LIVMapper::mapStatusTimerCallback, this));
}

void LIVMapper::mapStatusTimerCallback()
{
  std_msgs::msg::Int32MultiArray msg;
  msg.data.resize(4);
  msg.data[0] = static_cast<int>(voxelmap_manager ? voxelmap_manager->voxel_map_.size() : 0);
  msg.data[1] = static_cast<int>(voxelmap_manager ? voxelmap_manager->lru_size_ : 0);
  msg.data[2] = static_cast<int>(vio_manager ? vio_manager->feat_map.size() : 0);
  msg.data[3] = static_cast<int>(vio_manager ? vio_manager->feat_lru_size_ : 0);
  pubMapStatus->publish(msg);
}

void LIVMapper::StartLoopClosureThread()
{
  if (loop_closure_thread.joinable()) return;
  loop_closure_thread_stop.store(false);
  loop_closure_thread = std::thread(&LIVMapper::LoopClosureWorker, this);
  RCLCPP_INFO(node_->get_logger(), "[PoseGraph] Async loop closure thread started: queue_size=%d, detect_interval=%d",
              pose_graph_loop_queue_size, pose_graph_loop_detect_interval);
}

void LIVMapper::StopLoopClosureThread()
{
  loop_closure_thread_stop.store(true);
  cv_loop_queue.notify_all();
  if (loop_closure_thread.joinable())
  {
    loop_closure_thread.join();
    RCLCPP_INFO(node_->get_logger(), "[PoseGraph] Async loop closure thread stopped");
  }
}

void LIVMapper::EnqueueLoopClosureTask(long unsigned int keyframe_id,
                                       double time_stamp,
                                       const cv::Mat &keyframe_image)
{
  if (keyframe_image.empty()) return;

  PoseGraphLoopTask task;
  task.keyframe_id = keyframe_id;
  task.time_stamp = time_stamp;
  task.image = keyframe_image.clone();

  {
    std::lock_guard<std::mutex> lock(mtx_loop_queue);
    while (static_cast<int>(loop_closure_tasks.size()) >= pose_graph_loop_queue_size)
    {
      const long unsigned int dropped_id = loop_closure_tasks.front().keyframe_id;
      loop_closure_tasks.pop_front();
      RCLCPP_WARN(node_->get_logger(), "[PoseGraph] Loop queue full, dropping keyframe %lu", dropped_id);
    }
    loop_closure_tasks.push_back(std::move(task));
  }
  cv_loop_queue.notify_one();
}

void LIVMapper::LoopClosureWorker()
{
  while (rclcpp::ok() && !loop_closure_thread_stop.load())
  {
    PoseGraphLoopTask task;
    {
      std::unique_lock<std::mutex> lock(mtx_loop_queue);
      cv_loop_queue.wait(lock, [this]()
      {
        return loop_closure_thread_stop.load() || !loop_closure_tasks.empty();
      });
      if (loop_closure_thread_stop.load() && loop_closure_tasks.empty())
      {
        break;
      }
      task = std::move(loop_closure_tasks.front());
      loop_closure_tasks.pop_front();
    }

    ProcessLoopClosureTask(task);
  }
}

void LIVMapper::RequestPoseGraphFeedback(const std::string &source)
{
  std::lock_guard<std::mutex> lock(mtx_pose_graph);
  pending_pose_graph_feedback = true;
  pending_pose_graph_feedback_source = source;
}

void LIVMapper::ApplyPendingPoseGraphFeedback()
{
  std::string source;
  {
    std::lock_guard<std::mutex> lock(mtx_pose_graph);
    if (!pending_pose_graph_feedback) return;
    source = pending_pose_graph_feedback_source;
    pending_pose_graph_feedback = false;
  }
  applyPoseGraphPoseObservationUpdate(source);
}

void LIVMapper::ProcessLoopClosureTask(const PoseGraphLoopTask &task)
{
  if (!loop_detection_en || !orb_loop_detector || task.image.empty()) return;

  LoopResult loop_result;
  const auto loop_match_start = std::chrono::steady_clock::now();
  const auto orb_detect_start = std::chrono::steady_clock::now();
  const bool detected = orb_loop_detector->addKeyframeAndDetect(task.image,
                                                                task.time_stamp,
                                                                loop_result) &&
                        loop_result.detected;
  const double orb_detect_time_ms =
      std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - orb_detect_start).count();

  size_t keyframe_count = 0;
  {
    std::lock_guard<std::mutex> lock(mtx_pose_graph);
    if (loop_result.current_id >= 0)
    {
      const size_t detector_id = static_cast<size_t>(loop_result.current_id);
      if (orb_detector_to_kf_id.size() <= detector_id)
      {
        orb_detector_to_kf_id.resize(detector_id + 1, 0);
      }
      orb_detector_to_kf_id[detector_id] = task.keyframe_id;
    }
    keyframe_count = pose_graph_keyframes.size();
  }

  if (pose_graph_loop_timing_log_en)
  {
    RCLCPP_INFO(node_->get_logger(), "[PoseGraph][LoopTiming] keyframes=%zu, kf=%lu, orb_detect=%.2f ms, "
                "detected=%d, matched_id=%d, matches=%d, inliers=%d, bow=%.4f",
                keyframe_count, task.keyframe_id, orb_detect_time_ms,
                static_cast<int>(detected), loop_result.matched_id,
                loop_result.matches, loop_result.inliers, loop_result.bow_score);
  }

  if (!detected || loop_result.matched_id < 0)
  {
    return;
  }

  long unsigned int from_id = 0;
  const long unsigned int to_id = task.keyframe_id;

  Eigen::Matrix3d R_from, R_to;
  Eigen::Vector3d t_from, t_to;
  PointCloudXYZI::Ptr cloud_from;
  PointCloudXYZI::Ptr cloud_to;

  {
    std::lock_guard<std::mutex> lock(mtx_pose_graph);
    if (loop_result.matched_id >= static_cast<int>(orb_detector_to_kf_id.size()))
    {
      RCLCPP_WARN(node_->get_logger(), "[PoseGraph] Reject ORB loop for keyframe %lu: detector match id %d has no pose-graph mapping",
                  task.keyframe_id, loop_result.matched_id);
      return;
    }

    from_id = orb_detector_to_kf_id[loop_result.matched_id];
    if (from_id == 0)
    {
      RCLCPP_WARN(node_->get_logger(), "[PoseGraph] Reject ORB loop for keyframe %lu: detector match id %d maps to empty keyframe id",
                  task.keyframe_id, loop_result.matched_id);
      return;
    }

    auto from_it = std::find_if(pose_graph_keyframes.begin(), pose_graph_keyframes.end(),
                                [from_id](const ORB_SLAM3::KeyFrame *ptr)
                                {
                                  return ptr && ptr->mnId == from_id;
                                });
    auto to_it = std::find_if(pose_graph_keyframes.begin(), pose_graph_keyframes.end(),
                              [to_id](const ORB_SLAM3::KeyFrame *ptr)
                              {
                                return ptr && ptr->mnId == to_id;
                              });
    if (from_it == pose_graph_keyframes.end() || to_it == pose_graph_keyframes.end())
    {
      RCLCPP_WARN(node_->get_logger(), "[PoseGraph] Reject ORB loop %lu -> %lu: missing keyframe pose",
                  from_id, to_id);
      return;
    }

    (*from_it)->GetPose(R_from, t_from);
    (*to_it)->GetPose(R_to, t_to);

    if (pose_graph_loop_icp_verify_en)
    {
      auto cloud_from_it = pose_graph_keyframe_clouds.find(from_id);
      auto cloud_to_it = pose_graph_keyframe_clouds.find(to_id);
      if (cloud_from_it == pose_graph_keyframe_clouds.end() ||
          cloud_to_it == pose_graph_keyframe_clouds.end())
      {
        RCLCPP_WARN(node_->get_logger(), "[PoseGraph] Reject ORB loop %lu -> %lu: missing keyframe cloud",
                    from_id, to_id);
        return;
      }

      cloud_from = CopyFinitePointCloud(cloud_from_it->second);
      cloud_to = CopyFinitePointCloud(cloud_to_it->second);
    }
    keyframe_count = pose_graph_keyframes.size();
  }

  if (pose_graph_loop_icp_verify_en &&
      (!cloud_from || !cloud_to || cloud_from->size() < 20 || cloud_to->size() < 20))
  {
    RCLCPP_WARN(node_->get_logger(), "[PoseGraph] Reject ORB loop %lu -> %lu: insufficient finite cloud points (%zu, %zu)",
                from_id, to_id,
                cloud_from ? cloud_from->size() : 0,
                cloud_to ? cloud_to->size() : 0);
    return;
  }

  Eigen::Isometry3d T_from = Eigen::Isometry3d::Identity();
  T_from.linear() = R_from;
  T_from.translation() = t_from;
  Eigen::Isometry3d T_to = Eigen::Isometry3d::Identity();
  T_to.linear() = R_to;
  T_to.translation() = t_to;

  Eigen::Isometry3d loop_relative_pose = T_from.inverse() * T_to;
  int icp_inliers = 0;
  double icp_fitness = 0.0;
  const auto icp_verify_start = std::chrono::steady_clock::now();
  bool icp_verified = true;
  if (pose_graph_loop_icp_verify_en)
  {
    icp_verified = EstimateLoopRelativePoseWithIcp(cloud_from,
                                                   cloud_to,
                                                   T_from,
                                                   T_to,
                                                   pose_graph_config,
                                                   loop_relative_pose,
                                                   icp_inliers,
                                                   icp_fitness);
  }
  const double icp_verify_time_ms =
      pose_graph_loop_icp_verify_en ?
      std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - icp_verify_start).count() : 0.0;
  const double loop_match_total_ms =
      std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - loop_match_start).count();

  if (!icp_verified)
  {
    if (pose_graph_loop_timing_log_en)
    {
      RCLCPP_WARN(node_->get_logger(), "[PoseGraph] Reject ORB loop %lu -> %lu: ICP verification failed "
                  "(keyframes=%zu, icp=%.2f ms, total_match=%.2f ms)",
                  from_id, to_id, keyframe_count, icp_verify_time_ms, loop_match_total_ms);
    }
    else
    {
      RCLCPP_WARN(node_->get_logger(), "[PoseGraph] Reject ORB loop %lu -> %lu: ICP verification failed",
                  from_id, to_id);
    }
    return;
  }

  ORB_SLAM3::LoopClosureConstraint constraint;
  constraint.keyframe_id_from = from_id;
  constraint.keyframe_id_to = to_id;
  constraint.strategy = ORB_SLAM3::LoopClosureStrategy::STRATEGY_ORB;
  constraint.relative_pose = loop_relative_pose;
  constraint.orb_matches = loop_result.matches;
  constraint.orb_inliers = loop_result.inliers;
  constraint.orb_bow_score = loop_result.bow_score;
  constraint.scan_inlier_count = icp_inliers;
  constraint.scan_pc_score = static_cast<float>(1.0 / (1.0 + icp_fitness));
  constraint.information.setZero();
  constraint.information.block<3, 3>(0, 0) =
      Eigen::Matrix3d::Identity() * pose_graph_config.loop_closure.rotation_information_scale;
  constraint.information.block<3, 3>(3, 3) =
      Eigen::Matrix3d::Identity() * pose_graph_config.loop_closure.translation_information_scale;

  bool optimize_ok = false;
  {
    std::lock_guard<std::mutex> lock(mtx_pose_graph);
    if (pose_graph_optimizer && pose_graph_optimizer->addLoopConstraint(constraint))
    {
      if (pose_graph_loop_timing_log_en)
      {
        if (pose_graph_loop_icp_verify_en)
        {
          RCLCPP_INFO(node_->get_logger(), "[PoseGraph] Add ICP-verified ORB loop %lu -> %lu: keyframes=%zu, "
                      "matches=%d, orb_inliers=%d, icp_inliers=%d, fitness=%.4f, "
                      "orb=%.2f ms, icp=%.2f ms, total_match=%.2f ms",
                      from_id, to_id, pose_graph_keyframes.size(),
                      loop_result.matches, loop_result.inliers, icp_inliers, icp_fitness,
                      orb_detect_time_ms, icp_verify_time_ms, loop_match_total_ms);
        }
        else
        {
          RCLCPP_WARN(node_->get_logger(), "[PoseGraph] Add ORB loop without ICP verification %lu -> %lu: keyframes=%zu, "
                      "matches=%d, orb_inliers=%d, bow=%.4f, orb=%.2f ms, total_match=%.2f ms",
                      from_id, to_id, pose_graph_keyframes.size(),
                      loop_result.matches, loop_result.inliers, loop_result.bow_score,
                      orb_detect_time_ms, loop_match_total_ms);
        }
      }
      else
      {
        RCLCPP_INFO(node_->get_logger(), "[PoseGraph] Add ORB loop %lu -> %lu: matches=%d, orb_inliers=%d, icp_verify=%d",
                    from_id, to_id, loop_result.matches, loop_result.inliers,
                    static_cast<int>(pose_graph_loop_icp_verify_en));
      }

      std::vector<long unsigned int> recent_ids;
      recent_ids.push_back(from_id);
      recent_ids.push_back(to_id);
      const int iterations =
          pose_graph_optimizer->optimizeIncremental(pose_graph_keyframes, recent_ids, nullptr);
      optimize_ok = iterations > 0;
    }
  }

  if (optimize_ok)
  {
    RequestPoseGraphFeedback("loop");
  }
}

void LIVMapper::gnss_pose_cbk(const geometry_msgs::msg::PoseStamped::ConstSharedPtr &msg)
{
  if (!msg) return;

  Eigen::Vector3d position(msg->pose.position.x, msg->pose.position.y, msg->pose.position.z);
  if (!position.allFinite()) return;

  std::lock_guard<std::mutex> lock(mtx_gnss);
  latest_gnss_position = position;
  latest_gnss_covariance = Eigen::Matrix3d::Identity();
  const rclcpp::Time msg_stamp(msg->header.stamp);
  latest_gnss_stamp = msg_stamp.nanoseconds() == 0 ? node_->now() : msg_stamp;
  latest_gnss_quality = 100;
  has_latest_gnss = true;
}

void LIVMapper::gnss_fix_cbk(const sensor_msgs::msg::NavSatFix::ConstSharedPtr &msg)
{
  if (!msg) return;
  if (msg->status.status < sensor_msgs::msg::NavSatStatus::STATUS_FIX) return;
  if (!std::isfinite(msg->latitude) || !std::isfinite(msg->longitude) || !std::isfinite(msg->altitude)) return;

  Eigen::Matrix3d covariance = Eigen::Matrix3d::Identity();
  if (msg->position_covariance_type != sensor_msgs::msg::NavSatFix::COVARIANCE_TYPE_UNKNOWN)
  {
    for (int r = 0; r < 3; ++r)
    {
      for (int c = 0; c < 3; ++c)
      {
        covariance(r, c) = msg->position_covariance[r * 3 + c];
      }
    }
    if (covariance.determinant() <= 1e-12 || !covariance.allFinite())
    {
      covariance = Eigen::Matrix3d::Identity();
    }
  }

  std::lock_guard<std::mutex> lock(mtx_gnss);
  if (!has_gnss_enu_origin)
  {
    gnss_origin_lat = msg->latitude;
    gnss_origin_lon = msg->longitude;
    gnss_origin_alt = msg->altitude;
    has_gnss_enu_origin = true;
    RCLCPP_INFO(node_->get_logger(), "[PoseGraph][GNSS] ENU origin set: lat=%.9f, lon=%.9f, alt=%.3f",
                gnss_origin_lat, gnss_origin_lon, gnss_origin_alt);
  }

  latest_gnss_position = LlaToEnu(msg->latitude, msg->longitude, msg->altitude,
                                  gnss_origin_lat, gnss_origin_lon, gnss_origin_alt);
  latest_gnss_covariance = covariance;
  const rclcpp::Time msg_stamp(msg->header.stamp);
  latest_gnss_stamp = msg_stamp.nanoseconds() == 0 ? node_->now() : msg_stamp;
  latest_gnss_quality = 100;
  has_latest_gnss = true;
}

void LIVMapper::gnss_anomaly_cbk(const std_msgs::msg::Bool::ConstSharedPtr &msg)
{
  if (!msg) return;

  std::lock_guard<std::mutex> lock(mtx_gnss);
  latest_gnss_latched_anomaly = msg->data;
  latest_gnss_monitor_stamp = node_->now();
  has_gnss_monitor_status = true;
}

void LIVMapper::gnss_raw_anomaly_cbk(const std_msgs::msg::Bool::ConstSharedPtr &msg)
{
  if (!msg) return;

  std::lock_guard<std::mutex> lock(mtx_gnss);
  latest_gnss_raw_anomaly = msg->data;
  latest_gnss_raw_stamp = node_->now();
  has_gnss_raw_status = true;
}

bool LIVMapper::TryAddGNSSConstraintForKeyframe(ORB_SLAM3::KeyFrame *kf, double keyframe_time)
{
  if (!kf || !pose_graph_optimizer || !pose_graph_config.gnss.en) return false;

  Eigen::Vector3d gnss_position;
  Eigen::Matrix3d gnss_covariance;
  rclcpp::Time gnss_stamp;
  bool monitor_ok = true;
  int gnss_quality = 100;
  {
    std::lock_guard<std::mutex> lock(mtx_gnss);
    if (!has_latest_gnss) return false;
    if (use_gnss_monitor_gate)
    {
      if (!has_gnss_monitor_status || latest_gnss_latched_anomaly) return false;
      if (use_gnss_raw_gate && (!has_gnss_raw_status || latest_gnss_raw_anomaly)) return false;
      const double monitor_age = (node_->now() - latest_gnss_monitor_stamp).seconds();
      const double raw_age = use_gnss_raw_gate ?
          (node_->now() - latest_gnss_raw_stamp).seconds() : 0.0;
      monitor_ok = monitor_age <= gnss_monitor_stale_timeout &&
                   raw_age <= gnss_monitor_stale_timeout;
    }
    gnss_position = latest_gnss_position;
    gnss_covariance = latest_gnss_covariance;
    gnss_stamp = latest_gnss_stamp;
    gnss_quality = latest_gnss_quality;
  }

  if (!monitor_ok) return false;
  if (!gnss_position.allFinite() || !gnss_covariance.allFinite()) return false;

  const double gnss_time = gnss_stamp.seconds();
  if (gnss_time > 0.0 && keyframe_time > 0.0 &&
      std::fabs(gnss_time - keyframe_time) > gnss_max_time_diff)
  {
    return false;
  }

  if (has_last_gnss_constraint)
  {
    const double dt = keyframe_time - last_gnss_constraint_time;
    const double dist = (gnss_position - last_gnss_constraint_position).head<2>().norm();
    if (dt >= 0.0 && dt < pose_graph_config.gnss.min_time_between_constraints) return false;
    if (dist < pose_graph_config.gnss.min_position_update_distance) return false;
    if (pose_graph_config.gnss.enable_outlier_rejection &&
        (gnss_position - last_gnss_constraint_position).norm() > pose_graph_config.gnss.max_position_jump)
    {
      RCLCPP_WARN(node_->get_logger(), "[PoseGraph][GNSS] Reject jump: %.3f m",
                  (gnss_position - last_gnss_constraint_position).norm());
      return false;
    }
  }

  if (!pose_graph_config.gnss.use_covariance)
  {
    gnss_covariance = Eigen::Matrix3d::Identity();
  }
  if (!pose_graph_config.gnss.quality_weighting)
  {
    gnss_quality = 100;
  }

  const bool added = pose_graph_optimizer->addGNSSConstraint(kf->mnId, gnss_position, gnss_covariance, gnss_quality);
  if (added)
  {
    has_last_gnss_constraint = true;
    last_gnss_constraint_position = gnss_position;
    last_gnss_constraint_time = keyframe_time;
    RCLCPP_INFO(node_->get_logger(), "[PoseGraph][GNSS] Added constraint: KF=%lu, pos=(%.3f %.3f %.3f)",
                kf->mnId, gnss_position.x(), gnss_position.y(), gnss_position.z());
  }
  return added;
}

void LIVMapper::handleFirstFrame() 
{
  if (!is_first_frame)
  {
    _first_lidar_time = LidarMeasures.last_lio_update_time;
    p_imu->first_lidar_time = _first_lidar_time; // Only for IMU data log
    is_first_frame = true;
    cout << "FIRST LIDAR FRAME!" << endl;
  }
}

void LIVMapper::gravityAlignment() 
{
  if (!p_imu->imu_need_init && !gravity_align_finished) 
  {
    std::cout << "Gravity Alignment Starts" << std::endl;
    V3D ez(0, 0, -1), gz(_state.gravity);
    Quaterniond G_q_I0 = Quaterniond::FromTwoVectors(gz, ez);
    M3D G_R_I0 = G_q_I0.toRotationMatrix();

    _state.pos_end = G_R_I0 * _state.pos_end;
    _state.rot_end = G_R_I0 * _state.rot_end;
    _state.vel_end = G_R_I0 * _state.vel_end;
    _state.gravity = G_R_I0 * _state.gravity;
    gravity_align_finished = true;
    std::cout << "Gravity Alignment Finished" << std::endl;
  }
}

void LIVMapper::processImu() 
{
  // double t0 = omp_get_wtime();

  p_imu->Process2(LidarMeasures, _state, feats_undistort);

  if (gravity_align_en) gravityAlignment();

  state_propagat = _state;
  voxelmap_manager->state_ = _state;
  voxelmap_manager->feats_undistort_ = feats_undistort;

  // double t_prop = omp_get_wtime();

  // std::cout << "[ Mapping ] feats_undistort: " << feats_undistort->size() << std::endl;
  // std::cout << "[ Mapping ] predict cov: " << _state.cov.diagonal().transpose() << std::endl;
  // std::cout << "[ Mapping ] predict sta: " << state_propagat.pos_end.transpose() << state_propagat.vel_end.transpose() << std::endl;
}

void LIVMapper::stateEstimationAndMapping() 
{
  switch (LidarMeasures.lio_vio_flg) 
  {
    case VIO:
      handleVIO();
      break;
    case LIO:
    case LO:
      handleLIO();
      break;
  }
}

void LIVMapper::handleVIO() 
{
  euler_cur = RotMtoEuler(_state.rot_end);
  WriteStateLine(fout_pre,
                 LidarMeasures.last_lio_update_time - _first_lidar_time,
                 euler_cur,
                 _state,
                 feats_undistort->points.size(),
                 false);
    
  if (pcl_w_wait_pub == nullptr || pcl_w_wait_pub->empty()) 
  {
    std::cout << "[ VIO ] No point!!!" << std::endl;
    return;
  }

  if (LidarMeasures.measures.empty() || LidarMeasures.measures.back().img.empty())
  {
    RCLCPP_WARN(node_->get_logger(), "[VIO] Skip frame: empty image in synchronized package");
    return;
  }
    
  std::cout << "[ VIO ] Raw feature num: " << pcl_w_wait_pub->points.size() << std::endl;
  vio_manager->plot_flag = ShouldEnableVioPlotFlag(LidarMeasures.last_lio_update_time - _first_lidar_time, plot_time, frame_cnt);

  try
  {
    vio_manager->processFrame(LidarMeasures.measures.back().img, _pv_list, voxelmap_manager->voxel_map_, LidarMeasures.last_lio_update_time - _first_lidar_time);
  }
  catch (const std::exception &e)
  {
    RCLCPP_ERROR(node_->get_logger(), "[VIO] processFrame failed, skip current frame: %s", e.what());
    return;
  }

  UpdateImuPropagationStateIfEnabled(imu_prop_enable,
                                     _state,
                                     LidarMeasures.last_lio_update_time,
                                     ekf_finish_once,
                                     latest_ekf_state,
                                     latest_ekf_time,
                                     state_update_flg);

  // int size_sub_map = vio_manager->visual_sub_map_cur.size();
  // visual_sub_map->reserve(size_sub_map);
  // for (int i = 0; i < size_sub_map; i++) 
  // {
  //   PointType temp_map;
  //   temp_map.x = vio_manager->visual_sub_map_cur[i]->pos_[0];
  //   temp_map.y = vio_manager->visual_sub_map_cur[i]->pos_[1];
  //   temp_map.z = vio_manager->visual_sub_map_cur[i]->pos_[2];
  //   temp_map.intensity = 0.;
  //   visual_sub_map->push_back(temp_map);
  // }

  // if (NeedNewKeyframe(LidarMeasures.last_lio_update_time, _state.pos_end, Eigen::Quaterniond(_state.rot_end))) {
  //   pending_keyframe_from_vio = true;
  //   pending_keyframe_time = LidarMeasures.last_lio_update_time;
  // }

  publish_frame_world(pubLaserCloudFullRes, vio_manager);
  publish_img_rgb(pubImage, vio_manager);

  euler_cur = RotMtoEuler(_state.rot_end);
  WriteStateLine(fout_out,
                 LidarMeasures.last_lio_update_time - _first_lidar_time,
                 euler_cur,
                 _state,
                 feats_undistort->points.size(),
                 true);
}

void LIVMapper::handleLIO() 
{    
  euler_cur = RotMtoEuler(_state.rot_end);
  WriteStateLine(fout_pre,
                 LidarMeasures.last_lio_update_time - _first_lidar_time,
                 euler_cur,
                 _state,
                 feats_undistort->points.size(),
                 false);
           
  // NOTE: keep the original nullptr/empty check order to avoid behavior change.
  if (feats_undistort->empty() || (feats_undistort == nullptr)) 
  {
    std::cout << "[ LIO ]: No point!!!" << std::endl;
    return;
  }

  double t0 = omp_get_wtime();

  downSizeFilterSurf.setInputCloud(feats_undistort);
  downSizeFilterSurf.filter(*feats_down_body);
  
  double t_down = omp_get_wtime();

  feats_down_size = feats_down_body->points.size();
  voxelmap_manager->feats_down_body_ = feats_down_body;
  transformLidar(_state.rot_end, _state.pos_end, feats_down_body, feats_down_world);
  voxelmap_manager->feats_down_world_ = feats_down_world;
  voxelmap_manager->feats_down_size_ = feats_down_size;
  
  if (!lidar_map_inited) 
  {
    lidar_map_inited = true;
    voxelmap_manager->BuildVoxelMap();
  }

  double t1 = omp_get_wtime();

  voxelmap_manager->StateEstimation(state_propagat);
  _state = voxelmap_manager->state_;
  _pv_list = voxelmap_manager->pv_list_;

  double t2 = omp_get_wtime();

  UpdateImuPropagationStateIfEnabled(imu_prop_enable,
                                     _state,
                                     LidarMeasures.last_lio_update_time,
                                     ekf_finish_once,
                                     latest_ekf_state,
                                     latest_ekf_time,
                                     state_update_flg);

  if (pose_output_en) 
  {
    static bool pos_opend = false;
    std::ofstream evoFile;
    if (!pos_opend) 
    {
      evoFile.open(std::string(ROOT_DIR) + "Log/result/" + seq_name + ".txt", std::ios::out);
      pos_opend = true;
      if (!evoFile.is_open()) RCLCPP_ERROR(node_->get_logger(), "open fail\n");
    } 
    else 
    {
      evoFile.open(std::string(ROOT_DIR) + "Log/result/" + seq_name + ".txt", std::ios::app);
      if (!evoFile.is_open()) RCLCPP_ERROR(node_->get_logger(), "open fail\n");
    }
    Eigen::Matrix4d outT;
    Eigen::Quaterniond q(_state.rot_end);
    evoFile << std::fixed;
    evoFile << LidarMeasures.last_lio_update_time << " " << _state.pos_end[0] << " " << _state.pos_end[1] << " " << _state.pos_end[2] << " "
            << q.x() << " " << q.y() << " " << q.z() << " " << q.w() << std::endl;
  }
  
  euler_cur = RotMtoEuler(_state.rot_end);
  tf2::Quaternion geo_q;
  geo_q.setRPY(euler_cur(0), euler_cur(1), euler_cur(2));
  geoQuat.x = geo_q.x();
  geoQuat.y = geo_q.y();
  geoQuat.z = geo_q.z();
  geoQuat.w = geo_q.w();
  publish_odometry(pubOdomAftMapped);

  
  double t3 = omp_get_wtime();

  PointCloudXYZI::Ptr world_lidar(new PointCloudXYZI());
  transformLidar(_state.rot_end, _state.pos_end, feats_down_body, world_lidar);
  for (size_t i = 0; i < world_lidar->points.size(); i++) 
  {
    voxelmap_manager->pv_list_[i].point_w << world_lidar->points[i].x, world_lidar->points[i].y, world_lidar->points[i].z;
    M3D point_crossmat = voxelmap_manager->cross_mat_list_[i];
    M3D var = voxelmap_manager->body_cov_list_[i];
    var = (_state.rot_end * extR) * var * (_state.rot_end * extR).transpose() +
          (-point_crossmat) * _state.cov.block<3, 3>(0, 0) * (-point_crossmat).transpose() + _state.cov.block<3, 3>(3, 3);
    voxelmap_manager->pv_list_[i].var = var;
  }

  bool is_keyframe = NeedNewKeyframe(LidarMeasures.last_lio_update_time, _state.pos_end, Eigen::Quaterniond(_state.rot_end));
  
  if (is_keyframe) {
    cv::Mat keyframe_img;
    if (img_en)
    {
      std::lock_guard<std::mutex> lock(mtx_buffer);
      if (!img_buffer.empty()) keyframe_img = img_buffer.back().clone();
    }
    CommitKeyframeState(LidarMeasures.last_lio_update_time,
                        _state.pos_end,
                        Eigen::Quaterniond(_state.rot_end),
                        world_lidar,
                        keyframe_img);
  }
  voxelmap_manager->SetKeyFrame(is_keyframe);
  ApplyPendingPoseGraphFeedback();
  
  voxelmap_manager->UpdateVoxelMap(voxelmap_manager->pv_list_);
  std::cout << "[ LIO ] Update Voxel Map" << std::endl;
  _pv_list = voxelmap_manager->pv_list_;
  
  double t4 = omp_get_wtime();

  if(voxelmap_manager->config_setting_.map_sliding_en)
  {
    voxelmap_manager->mapSliding();
  }
  if (esdf_map_publisher && esdf_map_publisher->enabled())
  {
    esdf_map_publisher->submitPointCloud(world_lidar,
                                         _state.pos_end,
                                         sec2Stamp(LidarMeasures.last_lio_update_time));
  }
  
  PointCloudXYZI::Ptr laserCloudFullRes(dense_map_en ? feats_undistort : feats_down_body);
  int size = laserCloudFullRes->points.size();
  PointCloudXYZI::Ptr laserCloudWorld(new PointCloudXYZI(size, 1));

  for (int i = 0; i < size; i++) 
  {
    RGBpointBodyToWorld(&laserCloudFullRes->points[i], &laserCloudWorld->points[i]);
  }
  *pcl_w_wait_pub = *laserCloudWorld;

  // Fuse accumulated down-looking camera points (already in map frame)
  if (down_cam_fusion_en)
  {
    MergeDownCamWorldMapInto(pcl_w_wait_pub, down_cam_world_map, mtx_down_cam);
  }

  if (!img_en) publish_frame_world(pubLaserCloudFullRes, vio_manager);
  if (pub_effect_point_en) publish_effect_world(pubLaserCloudEffect, voxelmap_manager->ptpl_list_);
  if (voxelmap_manager->config_setting_.is_pub_plane_map_) voxelmap_manager->pubVoxelMap();
  publish_path(pubPath);
  publish_mavros(mavros_pose_publisher);

  frame_num++;
  aver_time_consu = aver_time_consu * (frame_num - 1) / frame_num + (t4 - t0) / frame_num;

  if (log_error_flag) 
  {
    double lio_res = (feats_down_size > 0) ?
                   std::accumulate(voxelmap_manager->ptpl_list_.begin(),
                                   voxelmap_manager->ptpl_list_.end(), 0.0,
                                   [](double s, const PointToPlane& p)
                                   { return s + fabs(p.dis_to_plane_); }) /
                   (voxelmap_manager->ptpl_list_.size() + 1e-6) : 0.0;
    RCLCPP_WARN_THROTTLE(node_->get_logger(), *node_->get_clock(), 1000, "[L3_LIO_RES] res=%.4f  eff=%zu",
                         lio_res, voxelmap_manager->ptpl_list_.size());

  }

  // aver_time_icp = aver_time_icp * (frame_num - 1) / frame_num + (t2 - t1) / frame_num;
  // aver_time_map_inre = aver_time_map_inre * (frame_num - 1) / frame_num + (t4 - t3) / frame_num;
  // aver_time_solve = aver_time_solve * (frame_num - 1) / frame_num + (solve_time) / frame_num;
  // aver_time_const_H_time = aver_time_const_H_time * (frame_num - 1) / frame_num + solve_const_H_time / frame_num;
  // printf("[ mapping time ]: per scan: propagation %0.6f downsample: %0.6f match: %0.6f solve: %0.6f  ICP: %0.6f  map incre: %0.6f total: %0.6f \n"
  //         "[ mapping time ]: average: icp: %0.6f construct H: %0.6f, total: %0.6f \n",
  //         t_prop - t0, t1 - t_prop, match_time, solve_time, t3 - t1, t5 - t3, t5 - t0, aver_time_icp, aver_time_const_H_time, aver_time_consu);

  // printf("\033[1;36m[ LIO mapping time ]: current scan: icp: %0.6f secs, map incre: %0.6f secs, total: %0.6f secs.\033[0m\n"
  //         "\033[1;36m[ LIO mapping time ]: average: icp: %0.6f secs, map incre: %0.6f secs, total: %0.6f secs.\033[0m\n",
  //         t2 - t1, t4 - t3, t4 - t0, aver_time_icp, aver_time_map_inre, aver_time_consu);
  if(log_time_flag)
  {
    printf("\033[1;34m+-------------------------------------------------------------+\033[0m\n");
    printf("\033[1;34m|                         LIO Mapping Time                    |\033[0m\n");
    printf("\033[1;34m+-------------------------------------------------------------+\033[0m\n");
    printf("\033[1;34m| %-29s | %-27s |\033[0m\n", "Algorithm Stage", "Time (secs)");
    printf("\033[1;34m+-------------------------------------------------------------+\033[0m\n");
    printf("\033[1;36m| %-29s | %-27f |\033[0m\n", "DownSample", t_down - t0);
    printf("\033[1;36m| %-29s | %-27f |\033[0m\n", "ICP", t2 - t1);
    printf("\033[1;36m| %-29s | %-27f |\033[0m\n", "updateVoxelMap", t4 - t3);
    printf("\033[1;34m+-------------------------------------------------------------+\033[0m\n");
    printf("\033[1;36m| %-29s | %-27f |\033[0m\n", "Current Total Time", t4 - t0);
    printf("\033[1;36m| %-29s | %-27f |\033[0m\n", "Average Total Time", aver_time_consu);
    printf("\033[1;34m+-------------------------------------------------------------+\033[0m\n");
  }

  euler_cur = RotMtoEuler(_state.rot_end);
  WriteStateLine(fout_out,
                 LidarMeasures.last_lio_update_time - _first_lidar_time,
                 euler_cur,
                 _state,
                 feats_undistort->points.size(),
                 true);
}

void LIVMapper::savePCD() 
{
  if (pcd_save_en && (pcl_wait_save->points.size() > 0 || pcl_wait_save_intensity->points.size() > 0) && pcd_save_interval < 0) 
  {
    std::string raw_points_dir = std::string(ROOT_DIR) + "Log/PCD/all_raw_points.pcd";
    std::string downsampled_points_dir = std::string(ROOT_DIR) + "Log/PCD/all_downsampled_points.pcd";
    pcl::PCDWriter pcd_writer;

    if (img_en)
    {
      pcl::PointCloud<pcl::PointXYZRGB>::Ptr downsampled_cloud(new pcl::PointCloud<pcl::PointXYZRGB>);
      pcl::VoxelGrid<pcl::PointXYZRGB> voxel_filter;
      voxel_filter.setInputCloud(pcl_wait_save);
      voxel_filter.setLeafSize(filter_size_pcd, filter_size_pcd, filter_size_pcd);
      voxel_filter.filter(*downsampled_cloud);
  
      pcd_writer.writeBinary(raw_points_dir, *pcl_wait_save); // Save the raw point cloud data
      std::cout << GREEN << "Raw point cloud data saved to: " << raw_points_dir 
                << " with point count: " << pcl_wait_save->points.size() << RESET << std::endl;
      
      pcd_writer.writeBinary(downsampled_points_dir, *downsampled_cloud); // Save the downsampled point cloud data
      std::cout << GREEN << "Downsampled point cloud data saved to: " << downsampled_points_dir 
                << " with point count after filtering: " << downsampled_cloud->points.size() << RESET << std::endl;

      if(colmap_output_en)
      {
        fout_points << "# 3D point list with one line of data per point\n";
        fout_points << "#  POINT_ID, X, Y, Z, R, G, B, ERROR\n";
        for (size_t i = 0; i < downsampled_cloud->size(); ++i) 
        {
            const auto& point = downsampled_cloud->points[i];
            fout_points << i << " "
                        << std::fixed << std::setprecision(6)
                        << point.x << " " << point.y << " " << point.z << " "
                        << static_cast<int>(point.r) << " "
                        << static_cast<int>(point.g) << " "
                        << static_cast<int>(point.b) << " "
                        << 0 << std::endl;
        }
      }
    }
    else
    {      
      pcd_writer.writeBinary(raw_points_dir, *pcl_wait_save_intensity);
      std::cout << GREEN << "Raw point cloud data saved to: " << raw_points_dir 
                << " with point count: " << pcl_wait_save_intensity->points.size() << RESET << std::endl;
    }
  }
}

void LIVMapper::run() 
{
  rclcpp::Rate rate(5000);
  while (rclcpp::ok()) 
  {
    rclcpp::spin_some(node_);
    if (!sync_packages(LidarMeasures)) 
    {
      rate.sleep();
      continue;
    }
    handleFirstFrame();

    processImu();

    // if (!p_imu->imu_time_init) continue;

    stateEstimationAndMapping();
  }
  savePCD();
}

void LIVMapper::prop_imu_once(StatesGroup &imu_prop_state, const double dt, V3D acc_avr, V3D angvel_avr)
{
  double mean_acc_norm = p_imu->IMU_mean_acc_norm;
  acc_avr = acc_avr * G_m_s2 / mean_acc_norm - imu_prop_state.bias_a;
  angvel_avr -= imu_prop_state.bias_g;

  M3D Exp_f = Exp(angvel_avr, dt);
  /* propogation of IMU attitude */
  imu_prop_state.rot_end = imu_prop_state.rot_end * Exp_f;

  /* Specific acceleration (global frame) of IMU */
  V3D acc_imu = imu_prop_state.rot_end * acc_avr + V3D(imu_prop_state.gravity[0], imu_prop_state.gravity[1], imu_prop_state.gravity[2]);

  /* propogation of IMU */
  imu_prop_state.pos_end = imu_prop_state.pos_end + imu_prop_state.vel_end * dt + 0.5 * acc_imu * dt * dt;

  /* velocity of IMU */
  imu_prop_state.vel_end = imu_prop_state.vel_end + acc_imu * dt;
}

void LIVMapper::imu_prop_callback()
{
  if (p_imu->imu_need_init || !new_imu || !ekf_finish_once) { return; }
  mtx_buffer_imu_prop.lock();
  new_imu = false; // 控制propagate频率和IMU频率一致
  if (imu_prop_enable && !prop_imu_buffer.empty())
  {
    static double last_t_from_lidar_end_time = 0;
    if (state_update_flg)
    {
      imu_propagate = latest_ekf_state;
      // drop all useless imu pkg
      while ((!prop_imu_buffer.empty() && stamp2Sec(prop_imu_buffer.front().header.stamp) < latest_ekf_time))
      {
        prop_imu_buffer.pop_front();
      }
      last_t_from_lidar_end_time = 0;
      for (int i = 0; i < prop_imu_buffer.size(); i++)
      {
        double t_from_lidar_end_time = stamp2Sec(prop_imu_buffer[i].header.stamp) - latest_ekf_time;
        double dt = t_from_lidar_end_time - last_t_from_lidar_end_time;
        // cout << "prop dt" << dt << ", " << t_from_lidar_end_time << ", " << last_t_from_lidar_end_time << endl;
        V3D acc_imu(prop_imu_buffer[i].linear_acceleration.x, prop_imu_buffer[i].linear_acceleration.y, prop_imu_buffer[i].linear_acceleration.z);
        V3D omg_imu(prop_imu_buffer[i].angular_velocity.x, prop_imu_buffer[i].angular_velocity.y, prop_imu_buffer[i].angular_velocity.z);
        prop_imu_once(imu_propagate, dt, acc_imu, omg_imu);
        last_t_from_lidar_end_time = t_from_lidar_end_time;
      }
      state_update_flg = false;
    }
    else
    {
      V3D acc_imu(newest_imu.linear_acceleration.x, newest_imu.linear_acceleration.y, newest_imu.linear_acceleration.z);
      V3D omg_imu(newest_imu.angular_velocity.x, newest_imu.angular_velocity.y, newest_imu.angular_velocity.z);
      double t_from_lidar_end_time = stamp2Sec(newest_imu.header.stamp) - latest_ekf_time;
      double dt = t_from_lidar_end_time - last_t_from_lidar_end_time;
      prop_imu_once(imu_propagate, dt, acc_imu, omg_imu);
      last_t_from_lidar_end_time = t_from_lidar_end_time;
    }

    V3D posi, vel_i;
    Eigen::Quaterniond q;
    posi = imu_propagate.pos_end;
    vel_i = imu_propagate.vel_end;
    q = Eigen::Quaterniond(imu_propagate.rot_end);
    imu_prop_odom.header.frame_id = "world";
    imu_prop_odom.header.stamp = newest_imu.header.stamp;
    imu_prop_odom.pose.pose.position.x = posi.x();
    imu_prop_odom.pose.pose.position.y = posi.y();
    imu_prop_odom.pose.pose.position.z = posi.z();
    imu_prop_odom.pose.pose.orientation.w = q.w();
    imu_prop_odom.pose.pose.orientation.x = q.x();
    imu_prop_odom.pose.pose.orientation.y = q.y();
    imu_prop_odom.pose.pose.orientation.z = q.z();
    imu_prop_odom.twist.twist.linear.x = vel_i.x();
    imu_prop_odom.twist.twist.linear.y = vel_i.y();
    imu_prop_odom.twist.twist.linear.z = vel_i.z();
    pubImuPropOdom->publish(imu_prop_odom);
  }
  mtx_buffer_imu_prop.unlock();
}

void LIVMapper::transformLidar(const Eigen::Matrix3d rot, const Eigen::Vector3d t, const PointCloudXYZI::Ptr &input_cloud, PointCloudXYZI::Ptr &trans_cloud)
{
  PointCloudXYZI().swap(*trans_cloud);
  trans_cloud->reserve(input_cloud->size());
  for (size_t i = 0; i < input_cloud->size(); i++)
  {
    pcl::PointXYZINormal p_c = input_cloud->points[i];
    Eigen::Vector3d p(p_c.x, p_c.y, p_c.z);
    p = (rot * (extR * p + extT) + t);
    PointType pi;
    pi.x = p(0);
    pi.y = p(1);
    pi.z = p(2);
    pi.intensity = p_c.intensity;
    trans_cloud->points.push_back(pi);
  }
}

void LIVMapper::pointBodyToWorld(const PointType &pi, PointType &po)
{
  V3D p_body(pi.x, pi.y, pi.z);
  V3D p_global(_state.rot_end * (extR * p_body + extT) + _state.pos_end);
  po.x = p_global(0);
  po.y = p_global(1);
  po.z = p_global(2);
  po.intensity = pi.intensity;
}

template <typename T> void LIVMapper::pointBodyToWorld(const Eigen::Matrix<T, 3, 1> &pi, Eigen::Matrix<T, 3, 1> &po)
{
  V3D p_body(pi[0], pi[1], pi[2]);
  V3D p_global(_state.rot_end * (extR * p_body + extT) + _state.pos_end);
  po[0] = p_global(0);
  po[1] = p_global(1);
  po[2] = p_global(2);
}

template <typename T> Eigen::Matrix<T, 3, 1> LIVMapper::pointBodyToWorld(const Eigen::Matrix<T, 3, 1> &pi)
{
  V3D p(pi[0], pi[1], pi[2]);
  p = (_state.rot_end * (extR * p + extT) + _state.pos_end);
  Eigen::Matrix<T, 3, 1> po(p[0], p[1], p[2]);
  return po;
}

void LIVMapper::RGBpointBodyToWorld(PointType const *const pi, PointType *const po)
{
  V3D p_body(pi->x, pi->y, pi->z);
  V3D p_global(_state.rot_end * (extR * p_body + extT) + _state.pos_end);
  po->x = p_global(0);
  po->y = p_global(1);
  po->z = p_global(2);
  po->intensity = pi->intensity;
}

void LIVMapper::standard_pcl_cbk(const sensor_msgs::msg::PointCloud2::ConstSharedPtr &msg)
{
  if (!lidar_en) return;
  mtx_buffer.lock();

  double cur_head_time = stamp2Sec(msg->header.stamp) + lidar_time_offset;
  // cout<<"got feature"<<endl;
  if (cur_head_time < last_timestamp_lidar)
  {
    RCLCPP_ERROR(node_->get_logger(), "lidar loop back, clear buffer");
    lid_raw_data_buffer.clear();
  }
  // RCLCPP_INFO(node_->get_logger(), "get point cloud at time: %.6f", stamp2Sec(msg->header.stamp));
  PointCloudXYZI::Ptr ptr(new PointCloudXYZI());
  p_pre->process(msg, ptr);
  lid_raw_data_buffer.push_back(ptr);
  lid_header_time_buffer.push_back(cur_head_time);
  while (lid_raw_data_buffer.size() > kMaxLidarBufferSize)
  {
    lid_raw_data_buffer.pop_front();
    lid_header_time_buffer.pop_front();
  }
  last_timestamp_lidar = cur_head_time;

  mtx_buffer.unlock();
  sig_buffer.notify_all();
}

// Down-looking camera point cloud callback (already in map frame "camera_init")
void LIVMapper::down_cam_pcl_cbk(const sensor_msgs::msg::PointCloud2::ConstSharedPtr &msg)
{
  if (!down_cam_fusion_en) return;

  PointCloudXYZI::Ptr tmp(new PointCloudXYZI());
  pcl::fromROSMsg(*msg, *tmp);

  std::lock_guard<std::mutex> lock(mtx_down_cam);
  if (!down_cam_world_map) down_cam_world_map.reset(new PointCloudXYZI());
  // Accumulate all down-looking camera points into a global map buffer
  *down_cam_world_map += *tmp;
}

void LIVMapper::livox_pcl_cbk(const livox_ros_driver2::msg::CustomMsg::ConstSharedPtr &msg_in)
{
  if (!lidar_en) return;
  mtx_buffer.lock();
  livox_ros_driver2::msg::CustomMsg::SharedPtr msg(new livox_ros_driver2::msg::CustomMsg(*msg_in));
  // if ((abs(stamp2Sec(msg->header.stamp) - last_timestamp_lidar) > 0.2 && last_timestamp_lidar > 0) || sync_jump_flag)
  // {
  //   RCLCPP_WARN(node_->get_logger(), "lidar jumps %.3f\n", stamp2Sec(msg->header.stamp) - last_timestamp_lidar);
  //   sync_jump_flag = true;
  //   msg->header.stamp = sec2Stamp(last_timestamp_lidar + 0.1);
  // }
  if (abs(last_timestamp_imu - stamp2Sec(msg->header.stamp)) > 1.0 && !imu_buffer.empty())
  {
    double timediff_imu_wrt_lidar = last_timestamp_imu - stamp2Sec(msg->header.stamp);
    printf("\033[95mSelf sync IMU and LiDAR, HARD time lag is %.10lf \n\033[0m", timediff_imu_wrt_lidar - 0.100);
    // imu_time_offset = timediff_imu_wrt_lidar;
  }

  double cur_head_time = stamp2Sec(msg->header.stamp);
  RCLCPP_DEBUG(node_->get_logger(), "Get LiDAR, its header time: %.6f", cur_head_time);
  if (cur_head_time < last_timestamp_lidar)
  {
    RCLCPP_ERROR(node_->get_logger(), "lidar loop back, clear buffer");
    lid_raw_data_buffer.clear();
  }
  // RCLCPP_INFO(node_->get_logger(), "get point cloud at time: %.6f", stamp2Sec(msg->header.stamp));
  PointCloudXYZI::Ptr ptr(new PointCloudXYZI());
  p_pre->process(msg, ptr);

  if (!ptr || ptr->empty()) {
    RCLCPP_ERROR(node_->get_logger(), "Received an empty point cloud");
    mtx_buffer.unlock();
    return;
  }

  lid_raw_data_buffer.push_back(ptr);
  lid_header_time_buffer.push_back(cur_head_time);
  while (lid_raw_data_buffer.size() > kMaxLidarBufferSize)
  {
    lid_raw_data_buffer.pop_front();
    lid_header_time_buffer.pop_front();
  }
  last_timestamp_lidar = cur_head_time;

  mtx_buffer.unlock();
  sig_buffer.notify_all();
}

void LIVMapper::imu_cbk(const sensor_msgs::msg::Imu::ConstSharedPtr &msg_in)
{
  if (!imu_en) return;

  if (last_timestamp_lidar < 0.0) return;
  // RCLCPP_INFO(node_->get_logger(), "get imu at time: %.6f", stamp2Sec(msg_in->header.stamp));
  sensor_msgs::msg::Imu::SharedPtr msg(new sensor_msgs::msg::Imu(*msg_in));
  msg->header.stamp = sec2Stamp(stamp2Sec(msg->header.stamp) - imu_time_offset);
  double timestamp = stamp2Sec(msg->header.stamp);

  if (fabs(last_timestamp_lidar - timestamp) > 0.5 && (!ros_driver_fix_en))
  {
    RCLCPP_WARN(node_->get_logger(), "IMU and LiDAR not synced! delta time: %lf .\n", last_timestamp_lidar - timestamp);
  }

  if (ros_driver_fix_en) timestamp += std::round(last_timestamp_lidar - timestamp);
  msg->header.stamp = sec2Stamp(timestamp);

  mtx_buffer.lock();

  if (last_timestamp_imu > 0.0 && timestamp < last_timestamp_imu)
  {
    mtx_buffer.unlock();
    sig_buffer.notify_all();
    RCLCPP_ERROR(node_->get_logger(), "imu loop back, offset: %lf \n", last_timestamp_imu - timestamp);
    return;
  }

  // if (last_timestamp_imu > 0.0 && timestamp > last_timestamp_imu + 0.2)
  // {

  //   RCLCPP_WARN(node_->get_logger(), "imu time stamp Jumps %0.4lf seconds \n", timestamp - last_timestamp_imu);
  //   mtx_buffer.unlock();
  //   sig_buffer.notify_all();
  //   return;
  // }

  last_timestamp_imu = timestamp;

  imu_buffer.push_back(msg);
  while (imu_buffer.size() > kMaxImuBufferSize)
  {
    imu_buffer.pop_front();
  }
  // cout<<"got imu: "<<timestamp<<" imu size "<<imu_buffer.size()<<endl;
  mtx_buffer.unlock();
  if (imu_prop_enable)
  {
    mtx_buffer_imu_prop.lock();
    if (imu_prop_enable && !p_imu->imu_need_init) { prop_imu_buffer.push_back(*msg); }
    while (prop_imu_buffer.size() > kMaxPropImuBufferSize)
    {
      prop_imu_buffer.pop_front();
    }
    newest_imu = *msg;
    new_imu = true;
    mtx_buffer_imu_prop.unlock();
  }
  sig_buffer.notify_all();
}

cv::Mat LIVMapper::getImageFromMsg(const sensor_msgs::msg::Image::ConstSharedPtr &img_msg)
{
  cv::Mat img;
  img = cv_bridge::toCvShare(img_msg, "bgr8")->image.clone();
  return img;
}

void LIVMapper::img_cbk(const sensor_msgs::msg::Image::ConstSharedPtr &msg_in)
{
  if (!img_en) return;
  sensor_msgs::msg::Image::SharedPtr msg(new sensor_msgs::msg::Image(*msg_in));
  // if ((abs(stamp2Sec(msg->header.stamp) - last_timestamp_img) > 0.2 && last_timestamp_img > 0) || sync_jump_flag)
  // {
  //   RCLCPP_WARN(node_->get_logger(), "img jumps %.3f\n", stamp2Sec(msg->header.stamp) - last_timestamp_img);
  //   sync_jump_flag = true;
  //   msg->header.stamp = sec2Stamp(last_timestamp_img + 0.1);
  // }

  // Hiliti2022 40Hz
  if (hilti_en)
  {
    static int frame_counter = 0;
    if (++frame_counter % 4 != 0) return;
  }
  // double msg_header_time =  stamp2Sec(msg->header.stamp);
  double msg_header_time = stamp2Sec(msg->header.stamp) + img_time_offset;
  if (abs(msg_header_time - last_timestamp_img) < 0.001) return;
  RCLCPP_DEBUG(node_->get_logger(), "Get image, its header time: %.6f", msg_header_time);
  if (last_timestamp_lidar < 0) return;

  if (msg_header_time < last_timestamp_img)
  {
    RCLCPP_ERROR(node_->get_logger(), "image loop back. \n");
    return;
  }

  mtx_buffer.lock();

  double img_time_correct = msg_header_time; // last_timestamp_lidar + 0.105;

  if (img_time_correct - last_timestamp_img < 0.02)
  {
    RCLCPP_WARN(node_->get_logger(), "Image need Jumps: %.6f", img_time_correct);
    mtx_buffer.unlock();
    sig_buffer.notify_all();
    return;
  }

  cv::Mat img_cur = getImageFromMsg(msg);
  img_buffer.push_back(img_cur);
  img_time_buffer.push_back(img_time_correct);
  while (img_buffer.size() > kMaxImageBufferSize)
  {
    img_buffer.pop_front();
    img_time_buffer.pop_front();
  }

  // RCLCPP_INFO(node_->get_logger(), "Correct Image time: %.6f", img_time_correct);

  last_timestamp_img = img_time_correct;
  // cv::imshow("img", img);
  // cv::waitKey(1);
  // cout<<"last_timestamp_img:::"<<last_timestamp_img<<endl;
  mtx_buffer.unlock();
  sig_buffer.notify_all();
}

bool LIVMapper::sync_packages(LidarMeasureGroup &meas)
{
  if (lid_raw_data_buffer.empty() && lidar_en) return false;
  if (img_buffer.empty() && img_en) return false;
  if (imu_buffer.empty() && imu_en) return false;

  switch (slam_mode_)
  {
  case ONLY_LIO:
  {
    if (meas.last_lio_update_time < 0.0) meas.last_lio_update_time = lid_header_time_buffer.front();
    if (!lidar_pushed)
    {
      // If not push the lidar into measurement data buffer
      meas.lidar = lid_raw_data_buffer.front(); // push the first lidar topic
      if (meas.lidar->points.size() <= 1) return false;

      meas.lidar_frame_beg_time = lid_header_time_buffer.front();                                                // generate lidar_frame_beg_time
      meas.lidar_frame_end_time = meas.lidar_frame_beg_time + meas.lidar->points.back().curvature / double(1000); // calc lidar scan end time
      meas.pcl_proc_cur = meas.lidar;
      lidar_pushed = true;                                                                                       // flag
    }

    if (imu_en && last_timestamp_imu < meas.lidar_frame_end_time)
    { // waiting imu message needs to be
      // larger than _lidar_frame_end_time,
      // make sure complete propagate.
      // RCLCPP_ERROR(node_->get_logger(), "out sync");
      return false;
    }

    struct MeasureGroup m; // standard method to keep imu message.

    m.imu.clear();
    m.lio_time = meas.lidar_frame_end_time;
    mtx_buffer.lock();
    while (!imu_buffer.empty())
    {
      if (stamp2Sec(imu_buffer.front()->header.stamp) > meas.lidar_frame_end_time) break;
      m.imu.push_back(imu_buffer.front());
      imu_buffer.pop_front();
    }
    lid_raw_data_buffer.pop_front();
    lid_header_time_buffer.pop_front();
    mtx_buffer.unlock();
    sig_buffer.notify_all();

    meas.lio_vio_flg = LIO; // process lidar topic, so timestamp should be lidar scan end.
    meas.measures.push_back(m);
    // RCLCPP_INFO(node_->get_logger(), "ONlY HAS LiDAR and IMU, NO IMAGE!");
    lidar_pushed = false; // sync one whole lidar scan.
    return true;

    break;
  }

  case LIVO:
  {
    /*** For LIVO mode, the time of LIO update is set to be the same as VIO, LIO
     * first than VIO imediatly ***/
    EKF_STATE last_lio_vio_flg = meas.lio_vio_flg;
    // double t0 = omp_get_wtime();
    switch (last_lio_vio_flg)
    {
    // double img_capture_time = meas.lidar_frame_beg_time + exposure_time_init;
    case WAIT:
    case VIO:
    {
      // printf("!!! meas.lio_vio_flg: %d \n", meas.lio_vio_flg);
      double img_capture_time = img_time_buffer.front() + exposure_time_init;
      /*** has img topic, but img topic timestamp larger than lidar end time,
       * process lidar topic. After LIO update, the meas.lidar_frame_end_time
       * will be refresh. ***/
      if (meas.last_lio_update_time < 0.0) meas.last_lio_update_time = lid_header_time_buffer.front();
      // printf("[ Data Cut ] wait \n");
      // printf("[ Data Cut ] last_lio_update_time: %lf \n",
      // meas.last_lio_update_time);

      double lid_newest_time = lid_header_time_buffer.back() + lid_raw_data_buffer.back()->points.back().curvature / double(1000);
      double imu_newest_time = stamp2Sec(imu_buffer.back()->header.stamp);

      if (img_capture_time < meas.last_lio_update_time + 0.00001)
      {
        img_buffer.pop_front();
        img_time_buffer.pop_front();
        RCLCPP_ERROR(node_->get_logger(), "[ Data Cut ] Throw one image frame! \n");
        return false;
      }

      if (img_capture_time > lid_newest_time || img_capture_time > imu_newest_time)
      {
        // RCLCPP_ERROR(node_->get_logger(), "lost first camera frame");
        // printf("img_capture_time, lid_newest_time, imu_newest_time: %lf , %lf
        // , %lf \n", img_capture_time, lid_newest_time, imu_newest_time);
        return false;
      }

      struct MeasureGroup m;

      // printf("[ Data Cut ] LIO \n");
      // printf("[ Data Cut ] img_capture_time: %lf \n", img_capture_time);
      m.imu.clear();
      m.lio_time = img_capture_time;
      mtx_buffer.lock();
      while (!imu_buffer.empty())
      {
        if (stamp2Sec(imu_buffer.front()->header.stamp) > m.lio_time) break;

        if (stamp2Sec(imu_buffer.front()->header.stamp) > meas.last_lio_update_time) m.imu.push_back(imu_buffer.front());

        imu_buffer.pop_front();
        // printf("[ Data Cut ] imu time: %lf \n",
        // stamp2Sec(imu_buffer.front()->header.stamp));
      }
      mtx_buffer.unlock();
      sig_buffer.notify_all();

      *(meas.pcl_proc_cur) = *(meas.pcl_proc_next);
      PointCloudXYZI().swap(*meas.pcl_proc_next);

      int lid_frame_num = lid_raw_data_buffer.size();
      int max_size = meas.pcl_proc_cur->size() + 24000 * lid_frame_num;
      meas.pcl_proc_cur->reserve(max_size);
      meas.pcl_proc_next->reserve(max_size);
      // deque<PointCloudXYZI::Ptr> lidar_buffer_tmp;

      while (!lid_raw_data_buffer.empty())
      {
        if (lid_header_time_buffer.front() > img_capture_time) break;
        auto pcl(lid_raw_data_buffer.front()->points);
        double frame_header_time(lid_header_time_buffer.front());
        float max_offs_time_ms = (m.lio_time - frame_header_time) * 1000.0f;

        for (int i = 0; i < pcl.size(); i++)
        {
          auto pt = pcl[i];
          if (pcl[i].curvature < max_offs_time_ms)
          {
            pt.curvature += (frame_header_time - meas.last_lio_update_time) * 1000.0f;
            meas.pcl_proc_cur->points.push_back(pt);
          }
          else
          {
            pt.curvature += (frame_header_time - m.lio_time) * 1000.0f;
            meas.pcl_proc_next->points.push_back(pt);
          }
        }
        lid_raw_data_buffer.pop_front();
        lid_header_time_buffer.pop_front();
      }

      meas.measures.push_back(m);
      meas.lio_vio_flg = LIO;
      // meas.last_lio_update_time = m.lio_time;
      // printf("!!! meas.lio_vio_flg: %d \n", meas.lio_vio_flg);
      // printf("[ Data Cut ] pcl_proc_cur number: %d \n", meas.pcl_proc_cur
      // ->points.size()); printf("[ Data Cut ] LIO process time: %lf \n",
      // omp_get_wtime() - t0);
      return true;
    }

    case LIO:
    {
      double img_capture_time = img_time_buffer.front() + exposure_time_init;
      meas.lio_vio_flg = VIO;
      // printf("[ Data Cut ] VIO \n");
      meas.measures.clear();
      double imu_time = stamp2Sec(imu_buffer.front()->header.stamp);

      struct MeasureGroup m;
      m.vio_time = img_capture_time;
      m.lio_time = meas.last_lio_update_time;
      m.img = img_buffer.front();
      mtx_buffer.lock();
      // while ((!imu_buffer.empty() && (imu_time < img_capture_time)))
      // {
      //   imu_time = stamp2Sec(imu_buffer.front()->header.stamp);
      //   if (imu_time > img_capture_time) break;
      //   m.imu.push_back(imu_buffer.front());
      //   imu_buffer.pop_front();
      //   printf("[ Data Cut ] imu time: %lf \n",
      //   stamp2Sec(imu_buffer.front()->header.stamp));
      // }
      img_buffer.pop_front();
      img_time_buffer.pop_front();
      mtx_buffer.unlock();
      sig_buffer.notify_all();
      meas.measures.push_back(m);
      lidar_pushed = false; // after VIO update, the _lidar_frame_end_time will be refresh.
      // printf("[ Data Cut ] VIO process time: %lf \n", omp_get_wtime() - t0);
      return true;
    }

    default:
    {
      // printf("!! WRONG EKF STATE !!");
      return false;
    }
      // return false;
    }
    break;
  }

  case ONLY_LO:
  {
    if (!lidar_pushed) 
    { 
      // If not in lidar scan, need to generate new meas
      if (lid_raw_data_buffer.empty())  return false;
      meas.lidar = lid_raw_data_buffer.front(); // push the first lidar topic
      meas.lidar_frame_beg_time = lid_header_time_buffer.front(); // generate lidar_beg_time
      meas.lidar_frame_end_time  = meas.lidar_frame_beg_time + meas.lidar->points.back().curvature / double(1000); // calc lidar scan end time
      lidar_pushed = true;             
    }
    struct MeasureGroup m; // standard method to keep imu message.
    m.lio_time = meas.lidar_frame_end_time;
    mtx_buffer.lock();
    lid_raw_data_buffer.pop_front();
    lid_header_time_buffer.pop_front();
    mtx_buffer.unlock();
    sig_buffer.notify_all();
    lidar_pushed = false; // sync one whole lidar scan.
    meas.lio_vio_flg = LO; // process lidar topic, so timestamp should be lidar scan end.
    meas.measures.push_back(m);
    return true;
    break;
  }

  default:
  {
    printf("!! WRONG SLAM TYPE !!");
    return false;
  }
  }
  RCLCPP_ERROR(node_->get_logger(), "out sync");
}

void LIVMapper::publish_img_rgb(const image_transport::Publisher &pubImage, VIOManagerPtr vio_manager)
{
  cv::Mat img_rgb = vio_manager->img_cp;
  cv_bridge::CvImage out_msg;
  out_msg.header.stamp = node_->now();
  // out_msg.header.frame_id = "camera_init";
  out_msg.encoding = sensor_msgs::image_encodings::BGR8;
  out_msg.image = img_rgb;
  pubImage.publish(out_msg.toImageMsg());
}

void LIVMapper::publish_frame_world(const rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr &pubLaserCloudFullRes, VIOManagerPtr vio_manager)
{
  if (pcl_w_wait_pub->empty()) return;
  PointCloudXYZRGB::Ptr laserCloudWorldRGB(new PointCloudXYZRGB());
  if (img_en)
  {
    static int pub_num = 1;
    *pcl_wait_pub += *pcl_w_wait_pub;
    if(pub_num == pub_scan_num)
    {
      pub_num = 1;
      size_t size = pcl_wait_pub->points.size();
      laserCloudWorldRGB->reserve(size);
      // double inv_expo = _state.inv_expo_time;
      cv::Mat img_rgb = vio_manager->img_rgb;
      for (size_t i = 0; i < size; i++)
      {
        PointTypeRGB pointRGB;
        pointRGB.x = pcl_wait_pub->points[i].x;
        pointRGB.y = pcl_wait_pub->points[i].y;
        pointRGB.z = pcl_wait_pub->points[i].z;

        V3D p_w(pcl_wait_pub->points[i].x, pcl_wait_pub->points[i].y, pcl_wait_pub->points[i].z);
        V3D pf(vio_manager->new_frame_->w2f(p_w)); if (pf[2] < 0) continue;
        V2D pc(vio_manager->new_frame_->w2c(p_w));

        if (vio_manager->new_frame_->cam_->isInFrame(pc.cast<int>(), 3)) // 100
        {
          V3F pixel = vio_manager->getInterpolatedPixel(img_rgb, pc);
          pointRGB.r = pixel[2];
          pointRGB.g = pixel[1];
          pointRGB.b = pixel[0];
          // pointRGB.r = pixel[2] * inv_expo; pointRGB.g = pixel[1] * inv_expo; pointRGB.b = pixel[0] * inv_expo;
          // if (pointRGB.r > 255) pointRGB.r = 255;
          // else if (pointRGB.r < 0) pointRGB.r = 0;
          // if (pointRGB.g > 255) pointRGB.g = 255;
          // else if (pointRGB.g < 0) pointRGB.g = 0;
          // if (pointRGB.b > 255) pointRGB.b = 255;
          // else if (pointRGB.b < 0) pointRGB.b = 0;
          if (pf.norm() > blind_rgb_points) laserCloudWorldRGB->push_back(pointRGB);
        }
      }
    }
    else
    {
      pub_num++;
    }
  }

  /*** Publish Frame ***/
  sensor_msgs::msg::PointCloud2 laserCloudmsg;
  if (img_en)
  {
    // cout << "RGB pointcloud size: " << laserCloudWorldRGB->size() << endl;
    pcl::toROSMsg(*laserCloudWorldRGB, laserCloudmsg);
  }
  else 
  { 
    pcl::toROSMsg(*pcl_w_wait_pub, laserCloudmsg); 
  }
  laserCloudmsg.header.stamp = node_->now(); //.fromSec(last_timestamp_lidar);
  laserCloudmsg.header.frame_id = "camera_init";
  pubLaserCloudFullRes->publish(laserCloudmsg);

  /**************** save map ****************/
  /* 1. make sure you have enough memories
  /* 2. noted that pcd save will influence the real-time performences **/
  if (pcd_save_en)
  {
    int size = feats_undistort->points.size();
    PointCloudXYZI::Ptr laserCloudWorld(new PointCloudXYZI(size, 1));
    static int scan_wait_num = 0;

    if (img_en)
    {
      *pcl_wait_save += *laserCloudWorldRGB;
    }
    else
    {
      *pcl_wait_save_intensity += *pcl_w_wait_pub;
    }
    scan_wait_num++;

    if ((pcl_wait_save->size() > 0 || pcl_wait_save_intensity->size() > 0) && pcd_save_interval > 0 && scan_wait_num >= pcd_save_interval)
    {
      pcd_index++;
      string all_points_dir(string(string(ROOT_DIR) + "Log/PCD/") + to_string(pcd_index) + string(".pcd"));
      pcl::PCDWriter pcd_writer;
      if (pcd_save_en)
      {
        cout << "current scan saved to /PCD/" << all_points_dir << endl;
        if (img_en)
        {
          pcd_writer.writeBinary(all_points_dir, *pcl_wait_save); // pcl::io::savePCDFileASCII(all_points_dir, *pcl_wait_save);
          PointCloudXYZRGB().swap(*pcl_wait_save);
        }
        else
        {
          pcd_writer.writeBinary(all_points_dir, *pcl_wait_save_intensity);
          PointCloudXYZI().swap(*pcl_wait_save_intensity);
        }        
        Eigen::Quaterniond q(_state.rot_end);
        fout_pcd_pos << _state.pos_end[0] << " " << _state.pos_end[1] << " " << _state.pos_end[2] << " " << q.w() << " " << q.x() << " " << q.y()
                     << " " << q.z() << " " << endl;
        scan_wait_num = 0;
      }
    }
  }
  if(laserCloudWorldRGB->size() > 0)  PointCloudXYZI().swap(*pcl_wait_pub); 
  PointCloudXYZI().swap(*pcl_w_wait_pub);
}

void LIVMapper::publish_visual_sub_map(const rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr &pubSubVisualMap)
{
  PointCloudXYZI::Ptr laserCloudFullRes(visual_sub_map);
  int size = laserCloudFullRes->points.size(); if (size == 0) return;
  PointCloudXYZI::Ptr sub_pcl_visual_map_pub(new PointCloudXYZI());
  *sub_pcl_visual_map_pub = *laserCloudFullRes;
  if (1)
  {
    sensor_msgs::msg::PointCloud2 laserCloudmsg;
    pcl::toROSMsg(*sub_pcl_visual_map_pub, laserCloudmsg);
    laserCloudmsg.header.stamp = node_->now();
    laserCloudmsg.header.frame_id = "camera_init";
    pubSubVisualMap->publish(laserCloudmsg);
  }
}

void LIVMapper::publish_effect_world(const rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr &pubLaserCloudEffect, const std::vector<PointToPlane> &ptpl_list)
{
  int effect_feat_num = ptpl_list.size();
  PointCloudXYZI::Ptr laserCloudWorld(new PointCloudXYZI(effect_feat_num, 1));
  for (int i = 0; i < effect_feat_num; i++)
  {
    laserCloudWorld->points[i].x = ptpl_list[i].point_w_[0];
    laserCloudWorld->points[i].y = ptpl_list[i].point_w_[1];
    laserCloudWorld->points[i].z = ptpl_list[i].point_w_[2];
  }
  sensor_msgs::msg::PointCloud2 laserCloudFullRes3;
  pcl::toROSMsg(*laserCloudWorld, laserCloudFullRes3);
  laserCloudFullRes3.header.stamp = node_->now();
  laserCloudFullRes3.header.frame_id = "camera_init";
  pubLaserCloudEffect->publish(laserCloudFullRes3);
}

bool LIVMapper::getCorrectedOutputPose(Eigen::Matrix3d &Rwb, Eigen::Vector3d &twb)
{
  Rwb = _state.rot_end;
  twb = _state.pos_end;

  std::lock_guard<std::mutex> lock(mtx_pose_graph);
  if (!pose_graph_en || !pose_graph_config.en || active_pose_graph_kf_id == 0)
  {
    return false;
  }

  auto raw_pose_it = pose_graph_raw_keyframe_poses.find(active_pose_graph_kf_id);
  if (raw_pose_it == pose_graph_raw_keyframe_poses.end())
  {
    return false;
  }

  auto kf_it = std::find_if(pose_graph_keyframes.begin(), pose_graph_keyframes.end(),
                            [this](const ORB_SLAM3::KeyFrame *ptr)
                            {
                              return ptr && ptr->mnId == active_pose_graph_kf_id;
                            });
  if (kf_it == pose_graph_keyframes.end())
  {
    return false;
  }

  Eigen::Matrix3d R_kf_opt;
  Eigen::Vector3d t_kf_opt;
  (*kf_it)->GetPose(R_kf_opt, t_kf_opt);

  const Eigen::Isometry3d T_kf_raw = raw_pose_it->second;
  const Eigen::Isometry3d T_kf_opt = MakePose(R_kf_opt, t_kf_opt);
  const Eigen::Isometry3d T_cur_raw = MakePose(_state.rot_end, _state.pos_end);
  const Eigen::Isometry3d T_delta = T_kf_raw.inverse() * T_cur_raw;
  const Eigen::Isometry3d T_cur_corrected = T_kf_opt * T_delta;

  Rwb = T_cur_corrected.linear();
  twb = T_cur_corrected.translation();
  return true;
}

bool LIVMapper::applyPoseGraphPoseObservationUpdate(const std::string &source)
{
  if (!pose_graph_feedback_en)
  {
    return false;
  }

  Eigen::Matrix3d R_obs;
  Eigen::Vector3d t_obs;
  if (!getCorrectedOutputPose(R_obs, t_obs))
  {
    return false;
  }

  Eigen::Matrix<double, 6, 1> residual;
  const Eigen::Matrix3d R_residual = _state.rot_end.transpose() * R_obs;
  residual.block<3, 1>(0, 0) = Log(R_residual);
  residual.block<3, 1>(3, 0) = t_obs - _state.pos_end;

  const double rot_residual_deg = residual.block<3, 1>(0, 0).norm() * 180.0 / M_PI;
  const double pos_residual = residual.block<3, 1>(3, 0).norm();
  if (rot_residual_deg > pose_graph_feedback_max_rot_residual_deg ||
      pos_residual > pose_graph_feedback_max_pos_residual)
  {
    RCLCPP_WARN(node_->get_logger(), "[PoseGraphFeedback] Reject %s update: rot=%.3fdeg trans=%.3fm",
                source.c_str(), rot_residual_deg, pos_residual);
    return false;
  }

  Eigen::Matrix<double, 6, DIM_STATE> H;
  H.setZero();
  H.block<3, 3>(0, 0) = Eigen::Matrix3d::Identity();
  H.block<3, 3>(3, 3) = Eigen::Matrix3d::Identity();

  const double rot_sigma =
      std::max(1e-6, pose_graph_feedback_rot_sigma_deg * M_PI / 180.0);
  const double pos_sigma = std::max(1e-6, pose_graph_feedback_pos_sigma);

  Eigen::Matrix<double, 6, 6> R_cov = Eigen::Matrix<double, 6, 6>::Zero();
  R_cov.block<3, 3>(0, 0) =
      Eigen::Matrix3d::Identity() * rot_sigma * rot_sigma;
  R_cov.block<3, 3>(3, 3) =
      Eigen::Matrix3d::Identity() * pos_sigma * pos_sigma;

  Eigen::Matrix<double, DIM_STATE, 6> PHt = _state.cov * H.transpose();
  Eigen::Matrix<double, 6, 6> S = H * PHt + R_cov;
  Eigen::Matrix<double, DIM_STATE, 6> K = PHt * S.inverse();
  Eigen::Matrix<double, DIM_STATE, 1> state_add = K * residual;

  _state += state_add;

  const Eigen::Matrix<double, DIM_STATE, DIM_STATE> I =
      Eigen::Matrix<double, DIM_STATE, DIM_STATE>::Identity();
  _state.cov = (I - K * H) * _state.cov;
  _state.cov = 0.5 * (_state.cov + _state.cov.transpose());

  {
    std::lock_guard<std::mutex> lock(mtx_pose_graph);
    auto raw_pose_it = pose_graph_raw_keyframe_poses.find(active_pose_graph_kf_id);
    if (raw_pose_it != pose_graph_raw_keyframe_poses.end())
    {
      auto kf_it = std::find_if(pose_graph_keyframes.begin(), pose_graph_keyframes.end(),
                                [this](const ORB_SLAM3::KeyFrame *ptr)
                                {
                                  return ptr && ptr->mnId == active_pose_graph_kf_id;
                                });
      if (kf_it != pose_graph_keyframes.end())
      {
        Eigen::Matrix3d R_kf_opt;
        Eigen::Vector3d t_kf_opt;
        (*kf_it)->GetPose(R_kf_opt, t_kf_opt);
        raw_pose_it->second = MakePose(R_kf_opt, t_kf_opt);
      }
    }
  }

  UpdateImuPropagationStateIfEnabled(imu_prop_enable,
                                     _state,
                                     LidarMeasures.last_lio_update_time,
                                     ekf_finish_once,
                                     latest_ekf_state,
                                     latest_ekf_time,
                                     state_update_flg);

  RCLCPP_INFO(node_->get_logger(), "[PoseGraphFeedback] Applied %s pose update: rot=%.3fdeg trans=%.3fm",
              source.c_str(), rot_residual_deg, pos_residual);
  return true;
}

template <typename T> void LIVMapper::set_posestamp(T &out)
{
  Eigen::Matrix3d Rwb;
  Eigen::Vector3d twb;
  getCorrectedOutputPose(Rwb, twb);
  Eigen::Quaterniond q(Rwb);
  q.normalize();

  out.position.x = twb(0);
  out.position.y = twb(1);
  out.position.z = twb(2);
  out.orientation.x = q.x();
  out.orientation.y = q.y();
  out.orientation.z = q.z();
  out.orientation.w = q.w();
}

void LIVMapper::publish_odometry(const rclcpp::Publisher<nav_msgs::msg::Odometry>::SharedPtr &pubOdomAftMapped)
{
  odomAftMapped.header.frame_id = "camera_init";
  odomAftMapped.child_frame_id = "aft_mapped";
  odomAftMapped.header.stamp = node_->now();
  set_posestamp(odomAftMapped.pose.pose);

  geometry_msgs::msg::TransformStamped transform;
  Eigen::Matrix3d Rwb;
  Eigen::Vector3d twb;
  getCorrectedOutputPose(Rwb, twb);
  Eigen::Quaterniond q_eigen(Rwb);
  q_eigen.normalize();
  transform.header.stamp = odomAftMapped.header.stamp;
  transform.header.frame_id = "camera_init";
  transform.child_frame_id = "aft_mapped";
  transform.transform.translation.x = twb(0);
  transform.transform.translation.y = twb(1);
  transform.transform.translation.z = twb(2);
  transform.transform.rotation.x = q_eigen.x();
  transform.transform.rotation.y = q_eigen.y();
  transform.transform.rotation.z = q_eigen.z();
  transform.transform.rotation.w = q_eigen.w();
  tf_broadcaster_->sendTransform(transform);
  pubOdomAftMapped->publish(odomAftMapped);
}

void LIVMapper::publish_mavros(const rclcpp::Publisher<geometry_msgs::msg::PoseStamped>::SharedPtr &mavros_pose_publisher)
{
  msg_body_pose.header.stamp = node_->now();
  msg_body_pose.header.frame_id = "camera_init";
  set_posestamp(msg_body_pose.pose);
  mavros_pose_publisher->publish(msg_body_pose);
}

void LIVMapper::publish_path(const rclcpp::Publisher<nav_msgs::msg::Path>::SharedPtr &pubPath)
{
  set_posestamp(msg_body_pose.pose);
  msg_body_pose.header.stamp = node_->now();
  msg_body_pose.header.frame_id = "camera_init";
  path.poses.push_back(msg_body_pose);
  pubPath->publish(path);
}

bool LIVMapper::NeedNewKeyframe(double time_stamp, const Eigen::Vector3d &pos, const Eigen::Quaterniond &rot) const
{
  if (!has_last_keyframe) return true;
  double dt = time_stamp - last_keyframe_time;
  double trans = (pos - last_keyframe_pos).norm();
  double rot_rad = Eigen::AngleAxisd(last_keyframe_rot.inverse() * rot).angle();
  double rot_deg = rot_rad * 57.2957795130823;
  return (dt >= keyframe_time_thresh) || (trans >= keyframe_distance_thresh) || (rot_deg >= keyframe_rotation_deg_thresh);
}

void LIVMapper::CommitKeyframeState(double time_stamp,
                                    const Eigen::Vector3d &pos,
                                    const Eigen::Quaterniond &rot,
                                    const PointCloudXYZI::Ptr &keyframe_cloud,
                                    const cv::Mat &keyframe_image)
{
  has_last_keyframe = true;
  last_keyframe_time = time_stamp;
  last_keyframe_pos = pos;
  last_keyframe_rot = rot;

  // Check module enable switches
  if (!pose_graph_en || !pose_graph_config.en || !pose_graph_optimizer)
  {
    return;
  }

  // Keep existing keyframe selection behavior; only add keyframe record for optimization graph.
  ORB_SLAM3::KeyFrame *kf = new ORB_SLAM3::KeyFrame();
  kf->SetPose(rot.toRotationMatrix(), pos);

  PointCloudXYZI::Ptr stored_cloud;
  if (keyframe_cloud && !keyframe_cloud->empty())
  {
    stored_cloud.reset(new PointCloudXYZI());
    pcl::copyPointCloud(*keyframe_cloud, *stored_cloud);
  }

  {
    std::lock_guard<std::mutex> lock(mtx_pose_graph);
    kf->mnId = next_pose_graph_kf_id++;
    pose_graph_keyframes.push_back(kf);
    pose_graph_raw_keyframe_poses[kf->mnId] = MakePose(rot.toRotationMatrix(), pos);
    active_pose_graph_kf_id = kf->mnId;
    if (stored_cloud)
    {
      pose_graph_keyframe_clouds[kf->mnId] = stored_cloud;
    }
    if (pose_graph_keyframe_count_log_en)
    {
      RCLCPP_INFO(node_->get_logger(), "[PoseGraph][Keyframes] count=%zu, latest_id=%lu",
                  pose_graph_keyframes.size(), kf->mnId);
    }
  }

  bool gnss_feedback_ready = false;
  {
    std::lock_guard<std::mutex> lock(mtx_pose_graph);
    if (TryAddGNSSConstraintForKeyframe(kf, time_stamp))
    {
      std::vector<long unsigned int> recent_ids;
      recent_ids.push_back(kf->mnId);
      const int iterations =
          pose_graph_optimizer->optimizeIncremental(pose_graph_keyframes, recent_ids, nullptr);
      gnss_feedback_ready = iterations > 0;
    }
  }
  if (gnss_feedback_ready)
  {
    applyPoseGraphPoseObservationUpdate("gnss");
  }

  // ORB loop detection and constraint injection (only if loop_detection_en is true)
  if (loop_detection_en && orb_loop_detector && !keyframe_image.empty())
  {
    if (kf->mnId % static_cast<long unsigned int>(pose_graph_loop_detect_interval) == 0)
    {
      if (pose_graph_loop_async_en)
      {
        EnqueueLoopClosureTask(kf->mnId, time_stamp, keyframe_image);
      }
      else
      {
        PoseGraphLoopTask task;
        task.keyframe_id = kf->mnId;
        task.time_stamp = time_stamp;
        task.image = keyframe_image.clone();
        ProcessLoopClosureTask(task);
      }
    }
  }
}
