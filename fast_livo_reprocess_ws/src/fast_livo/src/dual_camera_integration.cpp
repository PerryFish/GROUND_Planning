/*
  Integration Example: Front-looking VIO + Down-camera Processor
  
  This demonstrates how to use both cameras together:
  - Front camera: drives the EKF pose estimation
  - Down camera: generates point cloud for voxel mapping
  
  Both share the same body state and feed into the unified voxel mapper.
*/

#include <rclcpp/rclcpp.hpp>
#include <sensor_msgs/msg/image.hpp>
#include <sensor_msgs/msg/point_cloud2.hpp>
#include <nav_msgs/msg/odometry.hpp>
#include <pcl_conversions/pcl_conversions.h>
#include <cv_bridge/cv_bridge.h>
#include <message_filters/subscriber.h>
#include <message_filters/time_synchronizer.h>
#include <message_filters/sync_policies/approximate_time.h>
#include <message_filters/synchronizer.h>
#include <std_msgs/msg/header.hpp>
#include <vikit/camera_loader.h>
#include <vikit/pinhole_camera.h>

#include <algorithm>
#include <cmath>
#include <functional>
#include <chrono>
#include <type_traits>
#include <vector>

#include "down_cam_processor.h"

using namespace message_filters;

using DownStereoSyncPolicy = sync_policies::ApproximateTime<sensor_msgs::msg::Image, sensor_msgs::msg::Image>;

class DualCameraSystem {
private:
    rclcpp::Node::SharedPtr node_;

    // Down camera processor
    DownCamProcessor down_processor_;
    vk::AbstractCamera *down_cam_l_ = nullptr;
    vk::AbstractCamera *down_cam_r_ = nullptr;
    
    // ROS publishers
    rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr cloud_pub_;
    rclcpp::Publisher<nav_msgs::msg::Odometry>::SharedPtr odom_pub_;
    rclcpp::Publisher<sensor_msgs::msg::Image>::SharedPtr disp_pub_;
    rclcpp::Publisher<sensor_msgs::msg::PointCloud2>::SharedPtr cam_cloud_pub_;
    rclcpp::Subscription<nav_msgs::msg::Odometry>::SharedPtr odom_sub_;
    
    // Synchronizers for stereo pairs
    Subscriber<sensor_msgs::msg::Image> *down_left_sub_;
    Subscriber<sensor_msgs::msg::Image> *down_right_sub_;

    Synchronizer<DownStereoSyncPolicy> *down_stereo_sync_;
    
    // Undistortion
    bool do_undistort_ = false;
    bool undistort_ready_ = false;
    std::string dist_model_l_, dist_model_r_;
    std::vector<double> dist_coeffs_l_, dist_coeffs_r_;
    cv::Mat K_l_, K_r_; // camera matrices
    cv::Mat map1_l_, map2_l_, map1_r_, map2_r_;
    rclcpp::Publisher<sensor_msgs::msg::Image>::SharedPtr left_undist_pub_;
    rclcpp::Publisher<sensor_msgs::msg::Image>::SharedPtr right_undist_pub_;
    // store per-camera intrinsics for undistort (populated in initialize)
    double lfx_ = 0, lfy_ = 0, lcx_ = 0, lcy_ = 0;
    double rfx_ = 0, rfy_ = 0, rcx_ = 0, rcy_ = 0;
    
    // Configuration
    StereoConfig stereo_config_;
    SGBMConfig sgbm_config_;

    // topic names (from params)
    std::string down_left_topic_;
    std::string down_right_topic_;
    std::string front_image_topic_;

    // Current fused state from FAST-LIVO2 mapping node
    StatesGroup current_state_;
    bool has_state_ = false;
    std::string odom_topic_;

    // Only process every N-th stereo frame to reduce load
    int frame_skip_ = 3;   // default: process 1 out of 3 frames
    int frame_counter_ = 0;

    // Disparity visualization
    bool disp_vis_color_ = false;          // publish BGR8 colormap instead of mono8
    double disp_vis_clip_percent_ = 0.0;   // (0,100): clip upper range for better contrast
    

public:
    explicit DualCameraSystem(const rclcpp::Node::SharedPtr& node)
        : node_(node), down_left_sub_(nullptr), down_right_sub_(nullptr), down_stereo_sync_(nullptr) {}
    
    ~DualCameraSystem() {
        if (down_cam_l_) { delete down_cam_l_; down_cam_l_ = nullptr; }
        if (down_cam_r_) { delete down_cam_r_; down_cam_r_ = nullptr; }
        if (down_stereo_sync_) delete down_stereo_sync_;
        if (down_left_sub_) delete down_left_sub_;
        if (down_right_sub_) delete down_right_sub_;
    }

private:
    static std::string ros2ParamName(std::string name) {
        std::replace(name.begin(), name.end(), '/', '.');
        return name;
    }

    template <typename T>
    T param(const std::string& name, const T& default_value) {
        const std::string ros2_name = ros2ParamName(name);
        T value = default_value;
        if (node_->get_parameter(ros2_name, value)) {
            return value;
        }
        if constexpr (std::is_same<T, double>::value) {
            int64_t int_value = 0;
            if (node_->get_parameter(ros2_name, int_value)) {
                return static_cast<double>(int_value);
            }
        } else if constexpr (std::is_same<T, std::vector<double>>::value) {
            std::vector<int64_t> int_values;
            if (node_->get_parameter(ros2_name, int_values)) {
                std::vector<double> double_values;
                double_values.reserve(int_values.size());
                for (const auto int_value : int_values) {
                    double_values.push_back(static_cast<double>(int_value));
                }
                return double_values;
            }
        }
        if (!node_->has_parameter(ros2_name)) {
            try {
                node_->declare_parameter<T>(ros2_name, default_value);
            } catch (const rclcpp::exceptions::InvalidParameterTypeException &) {
                if constexpr (std::is_same<T, double>::value) {
                    node_->declare_parameter<int64_t>(ros2_name, static_cast<int64_t>(default_value));
                } else if constexpr (std::is_same<T, std::vector<double>>::value) {
                    node_->declare_parameter<std::vector<int64_t>>(ros2_name, std::vector<int64_t>{});
                } else {
                    throw;
                }
            }
        }
        if (node_->get_parameter(ros2_name, value)) {
            return value;
        }
        if constexpr (std::is_same<T, double>::value) {
            int64_t int_value = 0;
            if (node_->get_parameter(ros2_name, int_value)) {
                return static_cast<double>(int_value);
            }
        } else if constexpr (std::is_same<T, std::vector<double>>::value) {
            std::vector<int64_t> int_values;
            if (node_->get_parameter(ros2_name, int_values)) {
                std::vector<double> double_values;
                double_values.reserve(int_values.size());
                for (const auto int_value : int_values) {
                    double_values.push_back(static_cast<double>(int_value));
                }
                return double_values;
            }
        }
        return default_value;
    }

    template <typename T>
    bool getParam(const std::string& name, T& value) {
        const std::string ros2_name = ros2ParamName(name);
        if (node_->get_parameter(ros2_name, value)) {
            return true;
        }
        if constexpr (std::is_same<T, std::vector<double>>::value) {
            std::vector<int64_t> int_values;
            if (node_->get_parameter(ros2_name, int_values)) {
                value.clear();
                value.reserve(int_values.size());
                for (const auto int_value : int_values) {
                    value.push_back(static_cast<double>(int_value));
                }
                return true;
            }
        }
        return false;
    }

    bool loadCameraFromParams(const std::string& ns, vk::AbstractCamera*& cam) {
        const std::string prefix = ros2ParamName(ns);
        const std::string cam_model = param<std::string>(prefix + ".cam_model", "");
        if (cam_model == "Pinhole" || cam_model == "PinholeCamera") {
            cam = new vk::PinholeCamera(
                param<int>(prefix + ".cam_width", 0),
                param<int>(prefix + ".cam_height", 0),
                param<double>(prefix + ".scale", 1.0),
                param<double>(prefix + ".cam_fx", 0.0),
                param<double>(prefix + ".cam_fy", 0.0),
                param<double>(prefix + ".cam_cx", 0.0),
                param<double>(prefix + ".cam_cy", 0.0),
                param<double>(prefix + ".cam_d0", 0.0),
                param<double>(prefix + ".cam_d1", 0.0),
                param<double>(prefix + ".cam_d2", 0.0),
                param<double>(prefix + ".cam_d3", 0.0));
            return true;
        }
        if (cam_model == "EquidistantCamera") {
            cam = new vk::EquidistantCamera(
                param<int>(prefix + ".cam_width", 0),
                param<int>(prefix + ".cam_height", 0),
                param<double>(prefix + ".scale", 1.0),
                param<double>(prefix + ".cam_fx", 0.0),
                param<double>(prefix + ".cam_fy", 0.0),
                param<double>(prefix + ".cam_cx", 0.0),
                param<double>(prefix + ".cam_cy", 0.0),
                param<double>(prefix + ".k1", 0.0),
                param<double>(prefix + ".k2", 0.0),
                param<double>(prefix + ".k3", 0.0),
                param<double>(prefix + ".k4", 0.0));
            return true;
        }
        return false;
    }

public:
    
    bool initialize() {
        // Load configuration from ROS parameter server
        if (!loadConfiguration()) {
            RCLCPP_ERROR(node_->get_logger(), "Failed to load configuration");
            return false;
        }

        // Optional: allow overriding frame_skip via ROS param
        frame_skip_ = param<int>("down_cam/frame_skip", frame_skip_);

        // Disparity visualization params
        disp_vis_color_ = param<bool>("down_cam/disp_vis_color", false);
        disp_vis_clip_percent_ = param<double>("down_cam/disp_vis_clip_percent", 0.0);
        
        // Load down-looking camera models via vikit for left and right (namespaced)
        if (!loadCameraFromParams("down_cam/left", down_cam_l_)) {
            RCLCPP_ERROR(node_->get_logger(), "Failed to load vikit camera model for down_cam/left namespace");
            return false;
        }
        if (!loadCameraFromParams("down_cam/right", down_cam_r_)) {
            RCLCPP_ERROR(node_->get_logger(), "Failed to load vikit camera model for down_cam/right namespace");
            return false;
        }

        // Initialize down-camera processor with both cameras
        if (!down_processor_.initialize("", stereo_config_, sgbm_config_, down_cam_l_, down_cam_r_, node_)) {
            RCLCPP_ERROR(node_->get_logger(), "Failed to initialize down camera processor");
            return false;
        }
        
        // Set up ROS publishers
        cloud_pub_ = node_->create_publisher<sensor_msgs::msg::PointCloud2>("down_cam/point_cloud", rclcpp::QoS(1));
        odom_pub_ = node_->create_publisher<nav_msgs::msg::Odometry>("down_cam/odom", rclcpp::QoS(1));
        disp_pub_ = node_->create_publisher<sensor_msgs::msg::Image>("down_cam/disparity_vis", rclcpp::QoS(1));
        cam_cloud_pub_ = node_->create_publisher<sensor_msgs::msg::PointCloud2>("down_cam/camera_cloud", rclcpp::QoS(1));
        
        // Read topic names from params (topics.down_left / topics.down_right)
        down_left_topic_ = param<std::string>("topics/down_left", "/down_cam/left");
        down_right_topic_ = param<std::string>("topics/down_right", "/down_cam/right");
        
        RCLCPP_INFO(node_->get_logger(), "Configured down camera topics: left=%s right=%s odom_topic=%s",
                    down_left_topic_.c_str(), down_right_topic_.c_str(), odom_topic_.c_str());

        // Read optional distortion parameters for left/right.
        // Note: our repo config (`config/down_cam.yaml`) uses vikit-style keys:
        //   cam_fx/cam_fy/cam_cx/cam_cy and k1..k4 under `down_cam/left` and `down_cam/right`.
        // We also support an alternative format:
        //   fx/fy/cx/cy + dist_model + dist[]
        lfx_ = stereo_config_.fx; lfy_ = stereo_config_.fy; lcx_ = stereo_config_.cx; lcy_ = stereo_config_.cy;
        rfx_ = stereo_config_.fx; rfy_ = stereo_config_.fy; rcx_ = stereo_config_.cx; rcy_ = stereo_config_.cy;

        auto parseIntrinsicsAndDist = [&](const std::string& ns,
                                          bool is_left,
                                          double& fx, double& fy, double& cx, double& cy,
                                          std::string& dist_model,
                                          std::vector<double>& dist_coeffs) {
            // intrinsics
            fx = param<double>(ns + "/cam_fx", param<double>(ns + "/fx", fx));
            fy = param<double>(ns + "/cam_fy", param<double>(ns + "/fy", fy));
            cx = param<double>(ns + "/cam_cx", param<double>(ns + "/cx", cx));
            cy = param<double>(ns + "/cam_cy", param<double>(ns + "/cy", cy));

            // model -> OpenCV undistort choice
            dist_model = param<std::string>(ns + "/dist_model", dist_model);
            const std::string cam_model = param<std::string>(ns + "/cam_model", "");
            // vikit EquidistantCamera corresponds to OpenCV fisheye model
            if (cam_model.find("Equidistant") != std::string::npos) {
                dist_model = "fisheye";
            }

            // distortion coefficients
            dist_coeffs.clear();
            if (!getParam(ns + "/dist", dist_coeffs)) {
                // vikit-style fisheye coeffs (k1..k4)
                double k1 = 0.0, k2 = 0.0, k3 = 0.0, k4 = 0.0;
                const bool has_k1 = getParam(ns + "/k1", k1);
                const bool has_k2 = getParam(ns + "/k2", k2);
                const bool has_k3 = getParam(ns + "/k3", k3);
                const bool has_k4 = getParam(ns + "/k4", k4);
                if (has_k1 || has_k2 || has_k3 || has_k4) {
                    dist_coeffs.push_back(k1);
                    dist_coeffs.push_back(k2);
                    dist_coeffs.push_back(k3);
                    dist_coeffs.push_back(k4);
                }
            }

            if (!dist_coeffs.empty()) {
                RCLCPP_INFO(node_->get_logger(), "Down cam %s distortion: model=%s coeffs=%zu",
                            is_left ? "left" : "right", dist_model.c_str(), dist_coeffs.size());
            }
        };

        parseIntrinsicsAndDist("down_cam/left", true, lfx_, lfy_, lcx_, lcy_, dist_model_l_, dist_coeffs_l_);
        parseIntrinsicsAndDist("down_cam/right", false, rfx_, rfy_, rcx_, rcy_, dist_model_r_, dist_coeffs_r_);

        // apply left intrinsics to stereo_config used for depth reprojection
        stereo_config_.fx = lfx_;
        stereo_config_.fy = lfy_;
        stereo_config_.cx = lcx_;
        stereo_config_.cy = lcy_;

        if (!dist_coeffs_l_.empty() || !dist_coeffs_r_.empty()) {
            do_undistort_ = true;
            RCLCPP_INFO(node_->get_logger(), "Down cam distortion enabled. left_coeffs=%zu right_coeffs=%zu",
                        dist_coeffs_l_.size(), dist_coeffs_r_.size());
        }

        // Publishers for debug undistorted images
        left_undist_pub_ = node_->create_publisher<sensor_msgs::msg::Image>("/down_cam/left_undist", rclcpp::QoS(1));
        right_undist_pub_ = node_->create_publisher<sensor_msgs::msg::Image>("/down_cam/right_undist", rclcpp::QoS(1));

        // Subscribe to fused odometry from original FAST-LIVO2 node first.
        // Image subscribers and synchronizer will be created lazily after we receive the first odom
        odom_topic_ = param<std::string>("down_cam/odom_topic", "/aft_mapped_to_init");
        odom_sub_ = node_->create_subscription<nav_msgs::msg::Odometry>(
            odom_topic_, rclcpp::QoS(50), std::bind(&DualCameraSystem::odomCallback, this, std::placeholders::_1));
        
        RCLCPP_INFO(node_->get_logger(), "Dual camera system initialized successfully");
        RCLCPP_INFO(node_->get_logger(), "Subscribed to odom topic %s (queue=50)", odom_topic_.c_str());
        return true;
    }
    
private:
    void createDownStereoSubscriptionsIfNeeded() {
        if (down_left_sub_ || down_right_sub_ || down_stereo_sync_) return;

        down_left_sub_ = new Subscriber<sensor_msgs::msg::Image>(
            node_.get(), down_left_topic_, rclcpp::SensorDataQoS().get_rmw_qos_profile());
        down_right_sub_ = new Subscriber<sensor_msgs::msg::Image>(
            node_.get(), down_right_topic_, rclcpp::SensorDataQoS().get_rmw_qos_profile());

        down_stereo_sync_ = new Synchronizer<DownStereoSyncPolicy>(DownStereoSyncPolicy(10), *down_left_sub_, *down_right_sub_);
        down_stereo_sync_->setMaxIntervalDuration(rclcpp::Duration::from_seconds(0.02));
        down_stereo_sync_->registerCallback(
            std::bind(&DualCameraSystem::downCameraCallback, this, std::placeholders::_1, std::placeholders::_2));

        RCLCPP_INFO(node_->get_logger(),
                    "Down-camera subscribers created and ApproximateTime synchronizer registered (queue=10, max_dt=0.02s)");
    }

    void initUndistortMapsIfNeeded(int w, int h) {
        if (undistort_ready_) return;

        // Left camera matrix
        K_l_ = cv::Mat::eye(3, 3, CV_64F);
        K_l_.at<double>(0, 0) = stereo_config_.fx;
        K_l_.at<double>(1, 1) = stereo_config_.fy;
        K_l_.at<double>(0, 2) = stereo_config_.cx;
        K_l_.at<double>(1, 2) = stereo_config_.cy;

        // Right camera matrix (use stored right intrinsics if available)
        K_r_ = cv::Mat::eye(3, 3, CV_64F);
        K_r_.at<double>(0, 0) = rfx_;
        K_r_.at<double>(1, 1) = rfy_;
        K_r_.at<double>(0, 2) = rcx_;
        K_r_.at<double>(1, 2) = rcy_;

        // Build D matrices per-camera
        cv::Mat D_l(dist_coeffs_l_.size(), 1, CV_64F);
        for (size_t i = 0; i < dist_coeffs_l_.size(); ++i) D_l.at<double>(i, 0) = dist_coeffs_l_[i];
        cv::Mat D_r(dist_coeffs_r_.size(), 1, CV_64F);
        for (size_t i = 0; i < dist_coeffs_r_.size(); ++i) D_r.at<double>(i, 0) = dist_coeffs_r_[i];

        // Use fisheye model if requested per-camera, otherwise pinhole model
        if (dist_model_l_ == "fisheye") {
            cv::fisheye::initUndistortRectifyMap(K_l_, D_l, cv::Mat::eye(3,3,CV_64F), K_l_, cv::Size(w,h), CV_16SC2, map1_l_, map2_l_);
        } else {
            cv::initUndistortRectifyMap(K_l_, D_l, cv::Mat::eye(3,3,CV_64F), K_l_, cv::Size(w,h), CV_16SC2, map1_l_, map2_l_);
        }
        if (dist_model_r_ == "fisheye") {
            cv::fisheye::initUndistortRectifyMap(K_r_, D_r, cv::Mat::eye(3,3,CV_64F), K_r_, cv::Size(w,h), CV_16SC2, map1_r_, map2_r_);
        } else {
            cv::initUndistortRectifyMap(K_r_, D_r, cv::Mat::eye(3,3,CV_64F), K_r_, cv::Size(w,h), CV_16SC2, map1_r_, map2_r_);
        }

        undistort_ready_ = true;
        RCLCPP_INFO(node_->get_logger(), "Undistort maps initialized (left_model=%s right_model=%s)",
                    dist_model_l_.c_str(), dist_model_r_.c_str());
    }

    double computeDispVisMax(const cv::Mat& disp_float, double minv, double maxv) const {
        double vis_max = maxv;
        if (disp_vis_clip_percent_ <= 0.0 || disp_vis_clip_percent_ >= 100.0) return vis_max;

        cv::Mat flat = disp_float.reshape(1, 1);
        std::vector<float> vals;
        vals.reserve(static_cast<size_t>(flat.cols));
        const float* p = flat.ptr<float>(0);
        for (int i = 0; i < flat.cols; ++i) {
            float v = p[i];
            if (v > 1e-3f) vals.push_back(v);
        }
        if (vals.empty()) return vis_max;

        size_t k = static_cast<size_t>(std::lround((disp_vis_clip_percent_ / 100.0) * (vals.size() - 1)));
        std::nth_element(vals.begin(), vals.begin() + k, vals.end());
        vis_max = std::max<double>(minv + 1e-3, static_cast<double>(vals[k]));
        return vis_max;
    }

    void publishDispVisIfNeeded(const cv::Mat& disp_float, const std_msgs::msg::Header& header) {
        if (disp_float.empty()) return;
        if (disp_pub_->get_subscription_count() <= 0) return;

        // Normalize disparity to 8U for visualization
        Mat disp_8u;
        double minv, maxv;
        cv::minMaxLoc(disp_float, &minv, &maxv);

        const double vis_max = computeDispVisMax(disp_float, minv, maxv);
        if (vis_max - minv < 1e-3) {
            disp_8u = Mat::zeros(disp_float.size(), CV_8U);
        } else {
            Mat disp_clipped;
            cv::min(disp_float, vis_max, disp_clipped);
            disp_clipped.convertTo(
                disp_8u,
                CV_8U,
                255.0 / (vis_max - minv),
                -minv * 255.0 / (vis_max - minv));
        }

        if (disp_vis_color_) {
            Mat disp_color;
            cv::applyColorMap(disp_8u, disp_color, cv::COLORMAP_JET);
            sensor_msgs::msg::Image::SharedPtr disp_msg = cv_bridge::CvImage(header, "bgr8", disp_color).toImageMsg();
            disp_pub_->publish(*disp_msg);
        } else {
            sensor_msgs::msg::Image::SharedPtr disp_msg = cv_bridge::CvImage(header, "mono8", disp_8u).toImageMsg();
            disp_pub_->publish(*disp_msg);
        }
    }

    bool loadConfiguration() {
        // Load stereo intrinsics
        stereo_config_.fx = param<double>("down_cam/fx", 600.0);
        stereo_config_.fy = param<double>("down_cam/fy", 600.0);
        stereo_config_.cx = param<double>("down_cam/cx", 320.0);
        stereo_config_.cy = param<double>("down_cam/cy", 240.0);
        stereo_config_.baseline = param<double>("down_cam/baseline", 0.1);
        
        // Load extrinsics (camera to body frame)
        // Prefer a full rotation matrix if provided in params (down_cam/extR),
        // otherwise fall back to Euler angles at down_cam/extR/rx,ry,rz
        bool extR_loaded = false;
        std::vector<double> extR_param;
        if (getParam("down_cam/extR", extR_param)) {
            // ROS2 参数不再使用 ROS1 参数子树；这里支持原 YAML 的 9 元素扁平数组语义。
            if (extR_param.size() == 9) {
                Matrix3d R;
                for (int i = 0; i < 3; ++i) {
                    for (int j = 0; j < 3; ++j) {
                        R(i, j) = extR_param[i * 3 + j];
                    }
                }
                stereo_config_.extR = R;
                extR_loaded = true;
            } else {
                RCLCPP_WARN(node_->get_logger(),
                            "Failed to parse down_cam/extR matrix parameter; falling back to Euler params");
            }
        }

        double tx, ty, tz;
        tx = param<double>("down_cam/extT/x", 0.0);
        ty = param<double>("down_cam/extT/y", 0.0);
        tz = param<double>("down_cam/extT/z", 0.0);
        stereo_config_.extT = Vector3d(tx, ty, tz);

        if (!extR_loaded) {
            double rx=0.0, ry=0.0, rz=0.0;
            rx = param<double>("down_cam/extR/rx", 0.0);
            ry = param<double>("down_cam/extR/ry", 0.0);
            rz = param<double>("down_cam/extR/rz", 0.0);
            stereo_config_.extR = AngleAxisd(rz, Vector3d::UnitZ())
                                * AngleAxisd(ry, Vector3d::UnitY())
                                * AngleAxisd(rx, Vector3d::UnitX());
        }
        
        // Load filtering parameters
        stereo_config_.min_z = param<double>("down_cam/min_z", 0.1);
        stereo_config_.max_z = param<double>("down_cam/max_z", 5.0);
        stereo_config_.ground_filter = param<double>("down_cam/ground_filter", 0.0);
        stereo_config_.downsample_res = param<double>("down_cam/downsample_res", 0.0);
        
        // Load ROR (Radius Outlier Removal) filtering parameters
        stereo_config_.ror_radius = param<double>("down_cam/ror_radius", 0.15);
        stereo_config_.ror_min_neighbors = param<int>("down_cam/ror_min_neighbors", 5);
        
        // Load SGBM parameters
        sgbm_config_.minDisparity = param<int>("down_cam/sgbm/minDisparity", 0);
        sgbm_config_.numDisparities = param<int>("down_cam/sgbm/numDisparities", 96);
        sgbm_config_.blockSize = param<int>("down_cam/sgbm/blockSize", 7);
        sgbm_config_.uniquenessRatio = param<int>("down_cam/sgbm/uniquenessRatio", 15);
        sgbm_config_.disp12MaxDiff = param<int>("down_cam/sgbm/disp12MaxDiff", 1);
        sgbm_config_.preFilterCap = param<int>("down_cam/sgbm/preFilterCap", 63);
        sgbm_config_.speckleWindowSize = param<int>("down_cam/sgbm/speckleWindowSize", 50);
        sgbm_config_.speckleRange = param<int>("down_cam/sgbm/speckleRange", 1);

        // P1/P2: if provided in yaml, use them; otherwise compute defaults
        // According to OpenCV recommendations:
        //   P1 = 8 * img_channels * blockSize * blockSize
        //   P2 = 32 * img_channels * blockSize * blockSize
        // We use img_channels=1 because we feed grayscale images to SGBM.
        int p1_param = 0, p2_param = 0;
        bool has_p1 = getParam("down_cam/sgbm/P1", p1_param);
        bool has_p2 = getParam("down_cam/sgbm/P2", p2_param);
        int img_channels = 1;
        if (has_p1) sgbm_config_.P1 = p1_param;
        else sgbm_config_.P1 = 8 * img_channels * sgbm_config_.blockSize * sgbm_config_.blockSize;
        if (has_p2) sgbm_config_.P2 = p2_param;
        else sgbm_config_.P2 = 32 * img_channels * sgbm_config_.blockSize * sgbm_config_.blockSize;

        // WLS smoothing params
        sgbm_config_.use_wls = param<bool>("down_cam/sgbm/use_wls", false);
        sgbm_config_.wls_lambda = param<double>("down_cam/sgbm/wls_lambda", 8000.0);
        sgbm_config_.wls_sigma = param<double>("down_cam/sgbm/wls_sigma", 1.5);

        // Bilateral filter params for disparity
        sgbm_config_.use_bilateral = param<bool>("down_cam/sgbm/use_bilateral", true);
        sgbm_config_.bilateral_d = param<int>("down_cam/sgbm/bilateral_d", 9);
        sgbm_config_.bilateral_sigma_color = param<double>("down_cam/sgbm/bilateral_sigma_color", 75.0);
        sgbm_config_.bilateral_sigma_space = param<double>("down_cam/sgbm/bilateral_sigma_space", 75.0);

        // Disparity hole-filling iterations
        sgbm_config_.hole_fill_iterations = param<int>("down_cam/sgbm/hole_fill_iterations", 3);

        // Left-Right consistency check params
        sgbm_config_.use_lr_check = param<bool>("down_cam/sgbm/use_lr_check", false);

        sgbm_config_.lr_max_diff = param<double>("down_cam/sgbm/lr_max_diff", 2.0);
        RCLCPP_INFO(node_->get_logger(), "Configuration loaded successfully");
        return true;
    }

    // Receive pose from original FAST-LIVO2 mapping node
    void odomCallback(const nav_msgs::msg::Odometry::ConstSharedPtr& msg) {
        const geometry_msgs::msg::Point& p = msg->pose.pose.position;
        const geometry_msgs::msg::Quaternion& q = msg->pose.pose.orientation;

        current_state_.pos_end = V3D(p.x, p.y, p.z);
        Eigen::Quaterniond q_eig(q.w, q.x, q.y, q.z);
        current_state_.rot_end = q_eig.toRotationMatrix();

        RCLCPP_DEBUG(node_->get_logger(), "odomCallback: stamp=%.6f pos=(%.3f,%.3f,%.3f)",
                     rclcpp::Time(msg->header.stamp).seconds(), p.x, p.y, p.z);

        // If this is the first odom we received, create image subscribers and synchronizer
        if (!has_state_) {
            RCLCPP_INFO(node_->get_logger(), "Received first odometry on %s, enabling down-camera subscriptions",
                        odom_topic_.c_str());
            createDownStereoSubscriptionsIfNeeded();

            has_state_ = true;
        }


        // Optionally republish odom under down_cam namespace
        if (odom_pub_->get_subscription_count() > 0) {
            nav_msgs::msg::Odometry odom_out = *msg;
            odom_out.header.frame_id = msg->header.frame_id;
            odom_pub_->publish(odom_out);
        }
    }
    
    void downCameraCallback(const sensor_msgs::msg::Image::ConstSharedPtr& left_msg,
                           const sensor_msgs::msg::Image::ConstSharedPtr& right_msg) {
        if (!has_state_) {
            RCLCPP_WARN_THROTTLE(node_->get_logger(), *node_->get_clock(), 1000,
                                 "No odometry received yet, skip down camera frame");
            return;
        }

        // Process only every N-th frame to lighten SGBM & point cloud load
        frame_counter_++;
        if (frame_counter_ % frame_skip_ != 0) {
            return;
        }

        RCLCPP_DEBUG(node_->get_logger(), "downCameraCallback invoked: left_stamp=%.6f right_stamp=%.6f has_state=%d",
                     rclcpp::Time(left_msg->header.stamp).seconds(),
                     rclcpp::Time(right_msg->header.stamp).seconds(), has_state_);
        RCLCPP_INFO_THROTTLE(node_->get_logger(), *node_->get_clock(), 5000,
                             "Down camera callback stamps: L=%.6f R=%.6f",
                             rclcpp::Time(left_msg->header.stamp).seconds(),
                             rclcpp::Time(right_msg->header.stamp).seconds());
        try {
            // Convert ROS messages to OpenCV
            cv_bridge::CvImagePtr left_ptr = cv_bridge::toCvCopy(left_msg, sensor_msgs::image_encodings::BGR8);
            cv_bridge::CvImagePtr right_ptr = cv_bridge::toCvCopy(right_msg, sensor_msgs::image_encodings::BGR8);
            
            Mat left_img = left_ptr->image;
            Mat right_img = right_ptr->image;

            RCLCPP_DEBUG(node_->get_logger(), "Left image size: %dx%d, Right image size: %dx%d",
                         left_img.cols, left_img.rows, right_img.cols, right_img.rows);

            // Undistort / rectify if configured
            if (do_undistort_) {
                // prepare maps on first frame
                if (!undistort_ready_) {
                    initUndistortMapsIfNeeded(left_img.cols, left_img.rows);
                }

                Mat left_u, right_u;
                cv::remap(left_img, left_u, map1_l_, map2_l_, cv::INTER_LINEAR);
                cv::remap(right_img, right_u, map1_r_, map2_r_, cv::INTER_LINEAR);

                // publish undistorted images for debug
                if (left_undist_pub_->get_subscription_count() > 0) {
                    sensor_msgs::msg::Image::SharedPtr msg = cv_bridge::CvImage(left_msg->header, "bgr8", left_u).toImageMsg();
                    left_undist_pub_->publish(*msg);
                }
                if (right_undist_pub_->get_subscription_count() > 0) {
                    sensor_msgs::msg::Image::SharedPtr msg = cv_bridge::CvImage(right_msg->header, "bgr8", right_u).toImageMsg();
                    right_undist_pub_->publish(*msg);
                }

                // replace images used for processing
                left_img = left_u;
                right_img = right_u;
            }

            // // Process down camera using current body state from mapping odometry
            Mat disp_float;
            PointCloudXYZI::Ptr cloud(new PointCloudXYZI);
            PointCloudXYZI::Ptr cam_cloud(new PointCloudXYZI);
            const auto t0 = std::chrono::steady_clock::now();
            down_processor_.process(left_img, right_img, current_state_, cloud, &disp_float, cam_cloud);
            const double proc_dt = std::chrono::duration<double>(std::chrono::steady_clock::now() - t0).count();

            // Publish camera-frame point cloud (for debug)
            if (cam_cloud && !cam_cloud->empty() && cam_cloud_pub_->get_subscription_count() > 0) {
                sensor_msgs::msg::PointCloud2 cam_out;
                pcl::toROSMsg(*cam_cloud, cam_out);
                cam_out.header.stamp = left_msg->header.stamp;
                cam_out.header.frame_id = "down_cam_camera";
                cam_cloud_pub_->publish(cam_out);
            }

            // Publish point cloud in map frame (camera_init)
            if (cloud && !cloud->empty()) {
                sensor_msgs::msg::PointCloud2 output;
                pcl::toROSMsg(*cloud, output);
                output.header.stamp = left_msg->header.stamp;
                output.header.frame_id = "camera_init";
                cloud_pub_->publish(output);
                RCLCPP_INFO_THROTTLE(node_->get_logger(), *node_->get_clock(), 1000,
                                     "Published %lu points from down camera (proc=%.3fs)", cloud->size(), proc_dt);
            } else {
                RCLCPP_WARN_THROTTLE(node_->get_logger(), *node_->get_clock(), 2000,
                                     "Down camera produced empty point cloud (no valid depth/disparity), proc=%.3fs",
                                     proc_dt);
            }

            // 发布视差图（默认灰度，mono8，便于直观对比）
            publishDispVisIfNeeded(disp_float, left_msg->header);
        } catch (cv_bridge::Exception& e) {
            RCLCPP_ERROR(node_->get_logger(), "cv_bridge exception: %s", e.what());
        }
    }
};

int main(int argc, char** argv) {
    rclcpp::init(argc, argv);
    rclcpp::NodeOptions options;
    options.automatically_declare_parameters_from_overrides(true);
    auto node = std::make_shared<rclcpp::Node>("dual_camera_system", options);
    
    DualCameraSystem system(node);
    if (!system.initialize()) {
        RCLCPP_FATAL(node->get_logger(), "Failed to initialize dual camera system");
        rclcpp::shutdown();
        return -1;
    }
    
    rclcpp::spin(node);
    rclcpp::shutdown();
    return 0;
}
