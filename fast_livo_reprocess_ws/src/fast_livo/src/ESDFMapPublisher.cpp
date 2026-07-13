#include "ESDFMapPublisher.h"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <filesystem>
#include <fstream>
#include <limits>
#include <unordered_set>
#include <utility>

ESDFMapPublisher::ESDFMapPublisher(rclcpp::Node::SharedPtr &nh)
{
  ros2_param::param(nh, "esdf/en", enabled_, enabled_);
  ros2_param::param(nh, "esdf/topic", topic_, topic_);
  ros2_param::param(nh, "esdf/frame_id", frame_id_, frame_id_);
  ros2_param::param(nh, "esdf/resolution", resolution_, resolution_);
  ros2_param::param(nh, "esdf/size_x", size_x_, size_x_);
  ros2_param::param(nh, "esdf/size_y", size_y_, size_y_);
  ros2_param::param(nh, "esdf/size_z", size_z_, size_z_);
  ros2_param::param(nh, "esdf/max_distance", max_distance_, max_distance_);
  ros2_param::param(nh, "esdf/occupied_radius", occupied_radius_, occupied_radius_);
  ros2_param::param(nh, "esdf/publish_hz", publish_hz_, publish_hz_);
  ros2_param::param(nh, "esdf/publish_every_n_frames", publish_every_n_frames_, publish_every_n_frames_);
  ros2_param::param(nh, "esdf/save_en", save_en_, save_en_);
  ros2_param::param(nh, "esdf/save_path", save_path_, save_path_);
  ros2_param::param(nh, "esdf/save_every_n_publish", save_every_n_publish_, save_every_n_publish_);

  resolution_ = std::max(0.05, resolution_);
  size_x_ = std::max(resolution_, size_x_);
  size_y_ = std::max(resolution_, size_y_);
  size_z_ = std::max(resolution_, size_z_);
  max_distance_ = std::max(resolution_, max_distance_);
  occupied_radius_ = std::max(0.0, occupied_radius_);
  publish_hz_ = std::max(0.1, publish_hz_);
  publish_every_n_frames_ = std::max(1, publish_every_n_frames_);
  save_every_n_publish_ = std::max(1, save_every_n_publish_);

  nx_ = std::max(1, static_cast<int>(std::ceil(size_x_ / resolution_)));
  ny_ = std::max(1, static_cast<int>(std::ceil(size_y_ / resolution_)));
  nz_ = std::max(1, static_cast<int>(std::ceil(size_z_ / resolution_)));

  if (enabled_)
  {
    esdf_pub_ = nh->create_publisher<std_msgs::msg::Float32MultiArray>(topic_, 1);
    worker_ = std::thread(&ESDFMapPublisher::workerLoop, this);
    RCLCPP_INFO(rclcpp::get_logger("ESDFMapPublisher"), "[ESDF] enabled async topic=%s frame=%s hz=%.2f res=%.3f size=(%.2f %.2f %.2f) grid=(%d %d %d) save=%s path=%s",
             topic_.c_str(), frame_id_.c_str(), publish_hz_, resolution_, size_x_, size_y_, size_z_, nx_, ny_, nz_,
             save_en_ ? "true" : "false", save_path_.c_str());
  }
}

ESDFMapPublisher::~ESDFMapPublisher()
{
  {
    std::lock_guard<std::mutex> lock(mutex_);
    stop_worker_ = true;
  }
  cv_.notify_all();
  if (worker_.joinable())
  {
    worker_.join();
  }
}

void ESDFMapPublisher::submitPointCloud(const PointCloudXYZI::ConstPtr &cloud,
                                        const Eigen::Vector3d &center,
                                        const rclcpp::Time &stamp)
{
  if (!enabled_ || !esdf_pub_ || !cloud || cloud->empty() || !center.allFinite()) return;

  const auto now = std::chrono::steady_clock::now();
  {
    std::lock_guard<std::mutex> lock(mutex_);
    const double dt = !has_last_submit_wall_time_ ?
        std::numeric_limits<double>::infinity() :
        std::chrono::duration<double>(now - last_submit_wall_time_).count();
    if (dt < 1.0 / publish_hz_) return;
    last_submit_wall_time_ = now;
    has_last_submit_wall_time_ = true;
  }

  Snapshot snapshot;
  snapshot.center = center;
  snapshot.stamp = stamp;

  Eigen::Vector3d origin = center - Eigen::Vector3d(0.5 * nx_ * resolution_,
                                                    0.5 * ny_ * resolution_,
                                                    0.5 * nz_ * resolution_);
  origin = (origin.array() / resolution_).floor().matrix() * resolution_;
  const Eigen::Vector3d max_bound = origin + Eigen::Vector3d(nx_ * resolution_,
                                                            ny_ * resolution_,
                                                            nz_ * resolution_);

  std::unordered_set<size_t> occupied_cells;
  occupied_cells.reserve(cloud->size());
  snapshot.samples.reserve(std::min<size_t>(cloud->size(), static_cast<size_t>(nx_) * ny_ * nz_));
  for (const auto &point : cloud->points)
  {
    const Eigen::Vector3d p(point.x, point.y, point.z);
    int ix = 0, iy = 0, iz = 0;
    if (isInsideLocalMap(p, origin, max_bound) && worldToGrid(p, origin, ix, iy, iz))
    {
      const size_t idx = gridIndex(ix, iy, iz);
      if (occupied_cells.insert(idx).second)
      {
        const Eigen::Vector3d cell_center =
            origin + resolution_ * Eigen::Vector3d(ix + 0.5, iy + 0.5, iz + 0.5);
        snapshot.samples.push_back({cell_center, occupied_radius_});
      }
    }
  }

  {
    std::lock_guard<std::mutex> lock(mutex_);
    if (has_snapshot_)
    {
      ++dropped_snapshot_count_;
      if (dropped_snapshot_count_ % 100 == 0)
      {
        RCLCPP_WARN(rclcpp::get_logger("ESDFMapPublisher"), "[ESDF] Dropped %lu stale snapshots; keeping latest only",
                 static_cast<unsigned long>(dropped_snapshot_count_));
      }
    }
    latest_snapshot_ = std::move(snapshot);
    has_snapshot_ = true;
  }
  cv_.notify_one();
}

void ESDFMapPublisher::publishLocalESDF(const std::unordered_map<VOXEL_LOCATION, VoxelOctoTree *> &voxel_map,
                                        const Eigen::Vector3d &center,
                                        const rclcpp::Time &stamp)
{
  // Compatibility path only. Realtime LIVMapper uses submitPointCloud() so ESDF
  // never recursively walks the full VoxelOctoTree on the EKF/LIO thread.
  if (!enabled_ || !esdf_pub_) return;
  if (++frame_count_ % publish_every_n_frames_ != 0) return;
  if (!center.allFinite()) return;

  Eigen::Vector3d origin = center - Eigen::Vector3d(0.5 * nx_ * resolution_,
                                                    0.5 * ny_ * resolution_,
                                                    0.5 * nz_ * resolution_);
  origin = (origin.array() / resolution_).floor().matrix() * resolution_;
  const Eigen::Vector3d max_bound = origin + Eigen::Vector3d(nx_ * resolution_,
                                                            ny_ * resolution_,
                                                            nz_ * resolution_);

  Snapshot snapshot;
  snapshot.center = center;
  snapshot.stamp = stamp;
  snapshot.samples.reserve(voxel_map.size());
  for (const auto &kv : voxel_map)
  {
    collectObstacleSamples(kv.second, origin, max_bound, snapshot.samples);
  }

  publishSnapshot(snapshot);
}

void ESDFMapPublisher::workerLoop()
{
  while (rclcpp::ok())
  {
    Snapshot snapshot;
    {
      std::unique_lock<std::mutex> lock(mutex_);
      cv_.wait(lock, [this]()
      {
        return stop_worker_ || has_snapshot_;
      });
      if (stop_worker_) break;
      snapshot = std::move(latest_snapshot_);
      has_snapshot_ = false;
    }

    publishSnapshot(snapshot);
  }
}

void ESDFMapPublisher::publishSnapshot(const Snapshot &snapshot)
{
  if (!enabled_ || !esdf_pub_ || !snapshot.center.allFinite()) return;

  Eigen::Vector3d origin = snapshot.center - Eigen::Vector3d(0.5 * nx_ * resolution_,
                                                            0.5 * ny_ * resolution_,
                                                            0.5 * nz_ * resolution_);
  origin = (origin.array() / resolution_).floor().matrix() * resolution_;

  constexpr size_t kHeaderSize = 12;
  const size_t grid_count = static_cast<size_t>(nx_) * ny_ * nz_;
  const size_t total_size = kHeaderSize + grid_count;

  if (pub_buf_.layout.dim.size() != 1)
  {
    pub_buf_.layout.dim.resize(1);
    pub_buf_.layout.dim[0].label = "metadata_12_then_esdf_x_fastest";
  }
  pub_buf_.layout.dim[0].size = total_size;
  pub_buf_.layout.dim[0].stride = total_size;
  if (pub_buf_.data.size() != total_size)
  {
    pub_buf_.data.resize(total_size, static_cast<float>(max_distance_));
  }
  if (esdf_buf_.size() != grid_count) esdf_buf_.resize(grid_count);
  if (occupied_buf_.size() != grid_count) occupied_buf_.resize(grid_count);
  if (cached_esdf_buf_.size() != grid_count)
  {
    cached_esdf_buf_.resize(grid_count);
    has_cached_esdf_ = false;
  }

  std::fill(esdf_buf_.begin(), esdf_buf_.end(), static_cast<float>(max_distance_));
  std::fill(occupied_buf_.begin(), occupied_buf_.end(), static_cast<unsigned char>(0));
  std::fill(pub_buf_.data.begin() + kHeaderSize, pub_buf_.data.end(), static_cast<float>(max_distance_));

  pub_buf_.data[0] = static_cast<float>(origin.x());
  pub_buf_.data[1] = static_cast<float>(origin.y());
  pub_buf_.data[2] = static_cast<float>(origin.z());
  pub_buf_.data[3] = static_cast<float>(resolution_);
  pub_buf_.data[4] = static_cast<float>(nx_);
  pub_buf_.data[5] = static_cast<float>(ny_);
  pub_buf_.data[6] = static_cast<float>(nz_);
  pub_buf_.data[7] = static_cast<float>(max_distance_);
  pub_buf_.data[8] = static_cast<float>(snapshot.stamp.seconds());
  pub_buf_.data[9] = static_cast<float>(snapshot.samples.size());
  pub_buf_.data[10] = 1.0f; // signed distances: occupied cells are negative.
  pub_buf_.data[11] = static_cast<float>(occupied_radius_);

  const int occupied_radius_cells = std::max(0, static_cast<int>(std::ceil(occupied_radius_ / resolution_)));
  constexpr int kDistQuantization = 16;
  const int max_bucket_dist = std::max(1, static_cast<int>(std::ceil(max_distance_ / resolution_ * kDistQuantization)));
  const int inf_bucket_dist = max_bucket_dist + 1;
  const int step_axis = kDistQuantization;
  const int step_diag2 = std::max(1, static_cast<int>(std::lround(std::sqrt(2.0) * kDistQuantization)));
  const int step_diag3 = std::max(1, static_cast<int>(std::lround(std::sqrt(3.0) * kDistQuantization)));

  if (bucket_dist_buf_.size() != grid_count) bucket_dist_buf_.resize(grid_count);
  std::fill(bucket_dist_buf_.begin(), bucket_dist_buf_.end(), inf_bucket_dist);
  if (distance_buckets_.size() != static_cast<size_t>(max_bucket_dist + step_diag3 + 1))
  {
    distance_buckets_.resize(static_cast<size_t>(max_bucket_dist + step_diag3 + 1));
  }
  for (auto &bucket : distance_buckets_)
  {
    bucket.clear();
  }

  auto mixIndex = [](uint64_t value) -> uint64_t
  {
    value += 0x9e3779b97f4a7c15ULL;
    value = (value ^ (value >> 30)) * 0xbf58476d1ce4e5b9ULL;
    value = (value ^ (value >> 27)) * 0x94d049bb133111ebULL;
    return value ^ (value >> 31);
  };
  uint64_t obs_hash = 0;
  size_t occupied_count = 0;

  for (const auto &sample : snapshot.samples)
  {
    int cx = 0, cy = 0, cz = 0;
    if (!worldToGrid(sample.position, origin, cx, cy, cz)) continue;

    const double radius = std::max(0.0, sample.radius);
    const int radius_cells = std::max(occupied_radius_cells,
                                      static_cast<int>(std::ceil(radius / resolution_)));
    for (int dz = -radius_cells; dz <= radius_cells; ++dz)
    {
      const int iz = cz + dz;
      if (iz < 0 || iz >= nz_) continue;
      for (int dy = -radius_cells; dy <= radius_cells; ++dy)
      {
        const int iy = cy + dy;
        if (iy < 0 || iy >= ny_) continue;
        for (int dx = -radius_cells; dx <= radius_cells; ++dx)
        {
          const int ix = cx + dx;
          if (ix < 0 || ix >= nx_) continue;

          const Eigen::Vector3d cell_center =
              origin + resolution_ * Eigen::Vector3d(ix + 0.5, iy + 0.5, iz + 0.5);
          const double signed_dist = (cell_center - sample.position).norm() - radius;
          if (signed_dist > 0.5 * resolution_) continue;

          const size_t idx = gridIndex(ix, iy, iz);
          const float occupied_dist =
              static_cast<float>(std::max(-occupied_radius_, std::min(0.0, signed_dist)));
          if (!occupied_buf_[idx] || occupied_dist < esdf_buf_[idx])
          {
            if (!occupied_buf_[idx])
            {
              obs_hash ^= mixIndex(static_cast<uint64_t>(idx));
              ++occupied_count;
            }
            occupied_buf_[idx] = 1;
            esdf_buf_[idx] = occupied_dist;
            bucket_dist_buf_[idx] = 0;
            distance_buckets_[0].push_back(idx);
          }
        }
      }
    }
  }

  const Eigen::Vector3i cached_origin_grid =
      (cached_origin_ / resolution_).array().round().cast<int>();
  const Eigen::Vector3i origin_grid =
      (origin / resolution_).array().round().cast<int>();
  const bool same_origin =
      has_cached_esdf_ &&
      (cached_origin_grid - origin_grid).cwiseAbs().maxCoeff() == 0;
  if (same_origin &&
      obs_hash == cached_obs_hash_ &&
      occupied_count == cached_occupied_count_)
  {
    esdf_buf_ = cached_esdf_buf_;
    for (size_t i = 0; i < grid_count; ++i)
    {
      pub_buf_.data[kHeaderSize + i] = esdf_buf_[i];
    }
    esdf_pub_->publish(pub_buf_);
    if (save_en_ && (++save_publish_count_ % save_every_n_publish_ == 0))
    {
      saveESDFToFile(origin, snapshot.stamp, snapshot.samples.size(), pub_buf_.data);
    }
    return;
  }

  const std::array<std::array<int, 3>, 26> neighbor_offsets = {{
      {{-1, -1, -1}}, {{0, -1, -1}}, {{1, -1, -1}},
      {{-1,  0, -1}}, {{0,  0, -1}}, {{1,  0, -1}},
      {{-1,  1, -1}}, {{0,  1, -1}}, {{1,  1, -1}},
      {{-1, -1,  0}}, {{0, -1,  0}}, {{1, -1,  0}},
      {{-1,  0,  0}},                 {{1,  0,  0}},
      {{-1,  1,  0}}, {{0,  1,  0}}, {{1,  1,  0}},
      {{-1, -1,  1}}, {{0, -1,  1}}, {{1, -1,  1}},
      {{-1,  0,  1}}, {{0,  0,  1}}, {{1,  0,  1}},
      {{-1,  1,  1}}, {{0,  1,  1}}, {{1,  1,  1}}
  }};

  for (int bucket_idx = 0; bucket_idx <= max_bucket_dist; ++bucket_idx)
  {
    auto &bucket = distance_buckets_[bucket_idx];
    for (size_t bucket_pos = 0; bucket_pos < bucket.size(); ++bucket_pos)
    {
      const size_t idx = bucket[bucket_pos];
      if (bucket_dist_buf_[idx] != bucket_idx) continue;

      const int iz = static_cast<int>(idx / (static_cast<size_t>(nx_) * ny_));
      const size_t rem = idx - static_cast<size_t>(iz) * nx_ * ny_;
      const int iy = static_cast<int>(rem / nx_);
      const int ix = static_cast<int>(rem - static_cast<size_t>(iy) * nx_);

      for (const auto &offset : neighbor_offsets)
      {
        const int nx = ix + offset[0];
        const int ny = iy + offset[1];
        const int nz = iz + offset[2];
        if (nx < 0 || nx >= nx_ || ny < 0 || ny >= ny_ || nz < 0 || nz >= nz_) continue;

        const size_t next_idx = gridIndex(nx, ny, nz);
        if (occupied_buf_[next_idx]) continue;

        const int step_sum = offset[0] * offset[0] + offset[1] * offset[1] + offset[2] * offset[2];
        const int step = (step_sum == 1) ? step_axis : ((step_sum == 2) ? step_diag2 : step_diag3);
        const int next_bucket_dist = bucket_idx + step;
        if (next_bucket_dist < bucket_dist_buf_[next_idx] && next_bucket_dist <= max_bucket_dist)
        {
          bucket_dist_buf_[next_idx] = next_bucket_dist;
          esdf_buf_[next_idx] = static_cast<float>(next_bucket_dist) * static_cast<float>(resolution_ / kDistQuantization);
          distance_buckets_[next_bucket_dist].push_back(next_idx);
        }
      }
    }
  }

  for (size_t i = 0; i < grid_count; ++i)
  {
    pub_buf_.data[kHeaderSize + i] = esdf_buf_[i];
  }

  cached_origin_ = origin;
  cached_obs_hash_ = obs_hash;
  cached_occupied_count_ = occupied_count;
  cached_esdf_buf_ = esdf_buf_;
  has_cached_esdf_ = true;

  esdf_pub_->publish(pub_buf_);
  if (save_en_ && (++save_publish_count_ % save_every_n_publish_ == 0))
  {
    saveESDFToFile(origin, snapshot.stamp, snapshot.samples.size(), pub_buf_.data);
  }
}

void ESDFMapPublisher::saveESDFToFile(const Eigen::Vector3d &origin,
                                      const rclcpp::Time &stamp,
                                      const size_t sample_count,
                                      const std::vector<float> &data)
{
  if (save_path_.empty() || data.empty()) return;

  const std::filesystem::path path(save_path_);
  const std::filesystem::path parent = path.parent_path();
  std::error_code ec;
  if (!parent.empty())
  {
    std::filesystem::create_directories(parent, ec);
    if (ec)
    {
      RCLCPP_WARN(rclcpp::get_logger("ESDFMapPublisher"),
                  "[ESDF] Failed to create save directory %s: %s. Disable ESDF saving.",
                  parent.string().c_str(), ec.message().c_str());
      save_en_ = false;
      return;
    }
  }

  const std::filesystem::path tmp_path = path.string() + ".tmp";
  std::ofstream out(tmp_path, std::ios::binary | std::ios::trunc);
  if (!out)
  {
    RCLCPP_WARN(rclcpp::get_logger("ESDFMapPublisher"),
                "[ESDF] Failed to open save file %s. Disable ESDF saving.", tmp_path.string().c_str());
    save_en_ = false;
    return;
  }

  const char magic[8] = {'F', 'L', 'E', 'S', 'D', 'F', '1', '\0'};
  const uint32_t version = 1;
  const int32_t dims[3] = {nx_, ny_, nz_};
  const double origin_d[3] = {origin.x(), origin.y(), origin.z()};
  const double resolution = resolution_;
  const double max_distance = max_distance_;
  const double occupied_radius = occupied_radius_;
  const double stamp_sec = stamp.seconds();
  const uint64_t sample_count_u64 = static_cast<uint64_t>(sample_count);
  const uint64_t data_count = static_cast<uint64_t>(data.size());
  const uint32_t frame_id_len = static_cast<uint32_t>(frame_id_.size());

  out.write(magic, sizeof(magic));
  out.write(reinterpret_cast<const char *>(&version), sizeof(version));
  out.write(reinterpret_cast<const char *>(dims), sizeof(dims));
  out.write(reinterpret_cast<const char *>(origin_d), sizeof(origin_d));
  out.write(reinterpret_cast<const char *>(&resolution), sizeof(resolution));
  out.write(reinterpret_cast<const char *>(&max_distance), sizeof(max_distance));
  out.write(reinterpret_cast<const char *>(&occupied_radius), sizeof(occupied_radius));
  out.write(reinterpret_cast<const char *>(&stamp_sec), sizeof(stamp_sec));
  out.write(reinterpret_cast<const char *>(&sample_count_u64), sizeof(sample_count_u64));
  out.write(reinterpret_cast<const char *>(&data_count), sizeof(data_count));
  out.write(reinterpret_cast<const char *>(&frame_id_len), sizeof(frame_id_len));
  out.write(frame_id_.data(), frame_id_.size());
  out.write(reinterpret_cast<const char *>(data.data()), static_cast<std::streamsize>(data.size() * sizeof(float)));
  out.close();

  if (!out)
  {
    RCLCPP_WARN(rclcpp::get_logger("ESDFMapPublisher"),
                "[ESDF] Failed while writing save file %s. Disable ESDF saving.", tmp_path.string().c_str());
    save_en_ = false;
    return;
  }

  std::filesystem::rename(tmp_path, path, ec);
  if (ec)
  {
    RCLCPP_WARN(rclcpp::get_logger("ESDFMapPublisher"),
                "[ESDF] Failed to replace save file %s: %s. Disable ESDF saving.",
                path.string().c_str(), ec.message().c_str());
    save_en_ = false;
  }
}

bool ESDFMapPublisher::worldToGrid(const Eigen::Vector3d &point,
                                   const Eigen::Vector3d &origin,
                                   int &ix,
                                   int &iy,
                                   int &iz) const
{
  if (!point.allFinite()) return false;

  const Eigen::Vector3d rel = (point - origin) / resolution_;
  ix = static_cast<int>(std::floor(rel.x()));
  iy = static_cast<int>(std::floor(rel.y()));
  iz = static_cast<int>(std::floor(rel.z()));
  return ix >= 0 && ix < nx_ && iy >= 0 && iy < ny_ && iz >= 0 && iz < nz_;
}

void ESDFMapPublisher::collectObstacleSamples(const VoxelOctoTree *node,
                                              const Eigen::Vector3d &min_bound,
                                              const Eigen::Vector3d &max_bound,
                                              std::vector<ObstacleSample> &samples) const
{
  if (!node) return;

  const double node_edge = std::max(resolution_, 4.0 * static_cast<double>(node->quater_length_));
  const double node_radius = std::max(occupied_radius_, 0.5 * node_edge);

  if (node->plane_ptr_ && node->plane_ptr_->is_plane_)
  {
    const Eigen::Vector3d center = node->plane_ptr_->center_;
    if (isInsideLocalMap(center, min_bound, max_bound))
    {
      samples.push_back({center, node_radius});
    }
    return;
  }

  bool has_child = false;
  for (int i = 0; i < 8; ++i)
  {
    if (node->leaves_[i])
    {
      has_child = true;
      collectObstacleSamples(node->leaves_[i], min_bound, max_bound, samples);
    }
  }
  if (has_child) return;

  for (const auto &pv : node->temp_points_)
  {
    if (isInsideLocalMap(pv.point_w, min_bound, max_bound))
    {
      samples.push_back({pv.point_w, occupied_radius_});
    }
  }

  if (node->temp_points_.empty())
  {
    const Eigen::Vector3d center(node->voxel_center_[0], node->voxel_center_[1], node->voxel_center_[2]);
    if (isInsideLocalMap(center, min_bound, max_bound))
    {
      samples.push_back({center, node_radius});
    }
  }
}

bool ESDFMapPublisher::isInsideLocalMap(const Eigen::Vector3d &point,
                                        const Eigen::Vector3d &min_bound,
                                        const Eigen::Vector3d &max_bound) const
{
  return point.allFinite() &&
         point.x() >= min_bound.x() && point.x() <= max_bound.x() &&
         point.y() >= min_bound.y() && point.y() <= max_bound.y() &&
         point.z() >= min_bound.z() && point.z() <= max_bound.z();
}

size_t ESDFMapPublisher::gridIndex(const int ix, const int iy, const int iz) const
{
  return static_cast<size_t>(ix) + static_cast<size_t>(nx_) * (static_cast<size_t>(iy) + static_cast<size_t>(ny_) * iz);
}
