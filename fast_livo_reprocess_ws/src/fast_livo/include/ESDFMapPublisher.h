#ifndef ESDF_MAP_PUBLISHER_H_
#define ESDF_MAP_PUBLISHER_H_

#include "voxel_map.h"

#include <Eigen/Dense>
#include <rclcpp/rclcpp.hpp>
#include <std_msgs/msg/float32_multi_array.hpp>

#include <condition_variable>
#include <chrono>
#include <cstdint>
#include <mutex>
#include <string>
#include <thread>
#include <vector>

class ESDFMapPublisher
{
public:
  explicit ESDFMapPublisher(rclcpp::Node::SharedPtr &nh);
  ~ESDFMapPublisher();

  bool enabled() const { return enabled_; }

  void submitPointCloud(const PointCloudXYZI::ConstPtr &cloud,
                        const Eigen::Vector3d &center,
                        const rclcpp::Time &stamp);

  void publishLocalESDF(const std::unordered_map<VOXEL_LOCATION, VoxelOctoTree *> &voxel_map,
                        const Eigen::Vector3d &center,
                        const rclcpp::Time &stamp);

private:
  struct ObstacleSample
  {
    Eigen::Vector3d position = Eigen::Vector3d::Zero();
    double radius = 0.0;
  };

  struct Snapshot
  {
    std::vector<ObstacleSample> samples;
    Eigen::Vector3d center = Eigen::Vector3d::Zero();
    rclcpp::Time stamp;
  };

  void workerLoop();
  void publishSnapshot(const Snapshot &snapshot);
  void saveESDFToFile(const Eigen::Vector3d &origin,
                      const rclcpp::Time &stamp,
                      size_t sample_count,
                      const std::vector<float> &data);
  bool worldToGrid(const Eigen::Vector3d &point,
                   const Eigen::Vector3d &origin,
                   int &ix,
                   int &iy,
                   int &iz) const;
  void collectObstacleSamples(const VoxelOctoTree *node,
                              const Eigen::Vector3d &min_bound,
                              const Eigen::Vector3d &max_bound,
                              std::vector<ObstacleSample> &samples) const;

  bool isInsideLocalMap(const Eigen::Vector3d &point,
                        const Eigen::Vector3d &min_bound,
                        const Eigen::Vector3d &max_bound) const;

  size_t gridIndex(const int ix, const int iy, const int iz) const;

  rclcpp::Publisher<std_msgs::msg::Float32MultiArray>::SharedPtr esdf_pub_;
  bool enabled_ = false;
  std::string topic_ = "/planning/esdf_map";
  std::string frame_id_ = "camera_init";
  double resolution_ = 0.3;
  double size_x_ = 20.0;
  double size_y_ = 20.0;
  double size_z_ = 6.0;
  double max_distance_ = 5.0;
  double occupied_radius_ = 0.3;
  double publish_hz_ = 1.0;
  int publish_every_n_frames_ = 1;
  bool save_en_ = false;
  std::string save_path_ = "Log/ESDF/esdf_map.esdf";
  int save_every_n_publish_ = 1;
  int save_publish_count_ = 0;
  int frame_count_ = 0;
  int nx_ = 0;
  int ny_ = 0;
  int nz_ = 0;

  std::mutex mutex_;
  std::condition_variable cv_;
  std::thread worker_;
  bool stop_worker_ = false;
  bool has_snapshot_ = false;
  Snapshot latest_snapshot_;
  uint64_t dropped_snapshot_count_ = 0;
  std::chrono::steady_clock::time_point last_submit_wall_time_;
  bool has_last_submit_wall_time_ = false;

  std_msgs::msg::Float32MultiArray pub_buf_;
  std::vector<float> esdf_buf_;
  std::vector<unsigned char> occupied_buf_;
  std::vector<float> cached_esdf_buf_;
  std::vector<int> bucket_dist_buf_;
  std::vector<std::vector<size_t>> distance_buckets_;
  Eigen::Vector3d cached_origin_ = Eigen::Vector3d::Zero();
  uint64_t cached_obs_hash_ = 0;
  size_t cached_occupied_count_ = 0;
  bool has_cached_esdf_ = false;
};

#endif // ESDF_MAP_PUBLISHER_H_
