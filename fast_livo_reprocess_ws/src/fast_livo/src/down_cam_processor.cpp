#include "down_cam_processor.h"
#include "foundation_client.h"
#include "ros2_param_helper.h"
#include <opencv2/ximgproc.hpp>
#include <pcl/filters/voxel_grid.h>
#include <pcl/filters/radius_outlier_removal.h>
#include <pcl/filters/statistical_outlier_removal.h>
#include <pcl/filters/filter.h>
#include <pcl_conversions/pcl_conversions.h>
#include <rclcpp/rclcpp.hpp>
#include <limits>

namespace {
inline rclcpp::Logger DownCamLogger()
{
    return rclcpp::get_logger("DownCamProcessor");
}

inline rclcpp::Clock& DownCamLogClock()
{
    static rclcpp::Clock clock(RCL_STEADY_TIME);
    return clock;
}

inline cv::Mat ensureBgr8(const cv::Mat& img) {
    cv::Mat out = img;
    if (out.type() != CV_8UC3) {
        cv::cvtColor(out, out, cv::COLOR_GRAY2BGR);
    }
    return out;
}

inline cv::Mat ensureGray8(const cv::Mat& img) {
    cv::Mat out = img;
    if (out.channels() == 3) {
        cv::cvtColor(out, out, cv::COLOR_BGR2GRAY);
    }
    return out;
}
}

DownCamProcessor::DownCamProcessor() : is_initialized_(false), cam_l_(nullptr), cam_r_(nullptr) {}

DownCamProcessor::~DownCamProcessor() {}

bool DownCamProcessor::initialize(const string& config_file,
                                  const StereoConfig& stereo_cfg,
                                  const SGBMConfig& sgbm_cfg,
                                  vk::AbstractCamera* cam_l,
                                  vk::AbstractCamera* cam_r,
                                  rclcpp::Node::SharedPtr node) {
    node_ = node;
    stereo_cfg_ = stereo_cfg;
    sgbm_cfg_ = sgbm_cfg;
    cam_l_ = cam_l;
    cam_r_ = cam_r;

    // Allow selecting disparity backend
    if (node_) ros2_param::param(node_, "down_cam/use_foundation", use_foundation_, true);

    // Optional: disable pointcloud generation to reduce CPU load
    if (node_) ros2_param::param(node_, "down_cam/enable_pointcloud", enable_pointcloud_, true);
    
    // 加载图像边缘去除配置
    if (node_) ros2_param::param(node_, "down_camera/enable_image_crop", stereo_cfg_.enable_image_crop, false);
    if (node_) ros2_param::param(node_, "down_camera/crop_border", stereo_cfg_.crop_border, 0);
    
    if (stereo_cfg_.enable_image_crop && stereo_cfg_.crop_border > 0) {
        RCLCPP_INFO(DownCamLogger(), "DownCamProcessor: Image crop enabled (border=%d pixels)", stereo_cfg_.crop_border);
    }
    
    // Create left SGBM matcher (paramL in Python)
    sgbm_matcher_ = StereoSGBM::create(
        sgbm_cfg_.minDisparity,
        sgbm_cfg_.numDisparities,
        sgbm_cfg_.blockSize,
        sgbm_cfg_.P1,
        sgbm_cfg_.P2,
        sgbm_cfg_.disp12MaxDiff,
        sgbm_cfg_.preFilterCap,
        sgbm_cfg_.uniquenessRatio,
        sgbm_cfg_.speckleWindowSize,
        sgbm_cfg_.speckleRange,
        StereoSGBM::MODE_SGBM
    );

    // Create right matcher explicitly: paramR = paramL; paramR['minDisparity'] = -paramL['numDisparities']
    // and later compute(right_img, left_img) — same逻辑在 C++ 中实现
    if (sgbm_cfg_.use_wls || sgbm_cfg_.use_lr_check) {
        try {
            right_matcher_ = cv::StereoSGBM::create(
                -sgbm_cfg_.numDisparities,        // minDisparity for right matcher
                sgbm_cfg_.numDisparities,         // numDisparities 保持一致
                sgbm_cfg_.blockSize,
                sgbm_cfg_.P1,
                sgbm_cfg_.P2,
                sgbm_cfg_.disp12MaxDiff,
                sgbm_cfg_.preFilterCap,
                sgbm_cfg_.uniquenessRatio,
                sgbm_cfg_.speckleWindowSize,
                sgbm_cfg_.speckleRange,
                cv::StereoSGBM::MODE_SGBM);

            if (sgbm_cfg_.use_wls) {
                wls_filter_ = cv::ximgproc::createDisparityWLSFilter(sgbm_matcher_);
                wls_filter_->setLambda(sgbm_cfg_.wls_lambda);
                wls_filter_->setSigmaColor(sgbm_cfg_.wls_sigma);
                RCLCPP_INFO(DownCamLogger(), "DownCamProcessor: WLS disparity smoothing enabled (lambda=%.1f sigma=%.2f)", sgbm_cfg_.wls_lambda, sgbm_cfg_.wls_sigma);
            } else {
                wls_filter_.release();
            }
        } catch (const cv::Exception &e) {
            RCLCPP_WARN(DownCamLogger(), "DownCamProcessor: failed to initialize right matcher / WLS filter: %s", e.what());
            right_matcher_.release();
            wls_filter_.release();
        }
    }
    
    is_initialized_ = true;

    // Foundation disparity client (replace SGBM disparity computation in process())
    if (use_foundation_) {
        try {
            std::string endpoint;
            int jpeg_quality = 90;
            int timeout_ms = 2000;
            if (node_) ros2_param::param(node_, "foundation/endpoint", endpoint, std::string("tcp://127.0.0.1:5555"));
            if (node_) ros2_param::param(node_, "foundation/jpeg_quality", jpeg_quality, 90);
            if (node_) ros2_param::param(node_, "foundation/timeout_ms", timeout_ms, 2000);

            foundation_ = std::make_unique<FoundationClient>(endpoint, jpeg_quality, timeout_ms);
        } catch (...) {
            foundation_.reset();
            RCLCPP_WARN(DownCamLogger(), "DownCamProcessor: failed to create FoundationClient; disparity will be empty");
        }
    } else {
        foundation_.reset();
    }

    return true;
}

void DownCamProcessor::disparityToDepth(const Mat& disp, Mat& depth) {
    depth.create(disp.size(), CV_32F);
    for (int v = 0; v < disp.rows; v++) {
        for (int u = 0; u < disp.cols; u++) {
            float d = disp.at<float>(v, u);
            if (d <= 1e-3f) {
                depth.at<float>(v, u) = 0.0f;
            } else {
                depth.at<float>(v, u) = 
                    static_cast<float>((stereo_cfg_.fx * stereo_cfg_.baseline) / d);
            }
        }
    }
}

// 简单空洞填充：将视差<=阈值的位置，用邻域内可靠视差的均值迭代填充
void DownCamProcessor::fillDisparityHoles(Mat &disp, int max_iterations) {
    if (disp.empty() || disp.type() != CV_32F) return;

    const float eps = 1e-3f;
    const int rows = disp.rows;
    const int cols = disp.cols;

    for (int it = 0; it < max_iterations; ++it) {
        bool any_filled = false;
        Mat disp_new = disp.clone();

        for (int y = 0; y < rows; ++y) {
            for (int x = 0; x < cols; ++x) {
                float d = disp.at<float>(y, x);
                if (d > eps) continue; // 只填充空洞（无效或非常小的视差）

                float sum = 0.0f;
                int cnt = 0;
                // 8 邻域均值
                for (int dy = -1; dy <= 1; ++dy) {
                    int ny = y + dy;
                    if (ny < 0 || ny >= rows) continue;
                    for (int dx = -1; dx <= 1; ++dx) {
                        int nx = x + dx;
                        if (nx < 0 || nx >= cols) continue;
                        if (dx == 0 && dy == 0) continue;
                        float dn = disp.at<float>(ny, nx);
                        if (dn > eps) {
                            sum += dn;
                            ++cnt;
                        }
                    }
                }

                if (cnt > 0) {
                    disp_new.at<float>(y, x) = sum / static_cast<float>(cnt);
                    any_filled = true;
                }
            }
        }

        disp = disp_new;
        if (!any_filled) break; // 没有新的像素被填充，提前结束
    }
}

void DownCamProcessor::depthToPointCloud(const Mat& depth,
                                        const Mat& left_img,
                                        const StatesGroup& state,
                                        PointCloudXYZI::Ptr& cloud) {
    if (!cloud) return;
    cloud->clear();
    cloud->reserve(static_cast<size_t>(depth.rows) * static_cast<size_t>(depth.cols));

    const bool is_bgr = (left_img.type() == CV_8UC3);
    const bool is_gray = (left_img.type() == CV_8UC1);
    
    // 获取边缘去除后的ROI区域
    cv::Rect roi = getImageCropROI(depth.rows, depth.cols);
    
    static int debug_frame_counter = 0;
    bool should_debug = (debug_frame_counter++ % 100 == 0);  // Debug every 100 frames

    for (int v = roi.y; v < roi.y + roi.height; v++) {
        for (int u = roi.x; u < roi.x + roi.width; u++) {
            float z = depth.at<float>(v, u);
            if (z <= stereo_cfg_.min_z || z >= stereo_cfg_.max_z) continue;

            Vector3d p_cam;
            if (cam_l_ != nullptr) {
                Eigen::Vector3d ray = cam_l_->cam2world(static_cast<double>(u), static_cast<double>(v));
                if (fabs(ray.z()) < 1e-6) continue;
                ray *= static_cast<double>(z) / ray.z();
                p_cam = ray;
            } else {
                float x_cam = (u - stereo_cfg_.cx) * z / stereo_cfg_.fx;
                float y_cam = (v - stereo_cfg_.cy) * z / stereo_cfg_.fy;
                p_cam = Vector3d(x_cam, y_cam, z);
            }

            Vector3d p_body = stereo_cfg_.extR * p_cam + stereo_cfg_.extT;
            
            // Debug: check center point transformation
            if (should_debug && (v == depth.rows/2) && (u == depth.cols/2)) {
                RCLCPP_INFO_THROTTLE(DownCamLogger(), DownCamLogClock(), 5000, 
                    "DEBUG depth->cloud transform (center pixel):\n"
                    "  p_cam: [%.6f, %.6f, %.6f] m\n"
                    "  p_body= extR*p_cam + extT: [%.6f, %.6f, %.6f] m\n"
                    "  p_world= rot*p_body + pos: [%.6f, %.6f, %.6f] m",
                    p_cam.x(), p_cam.y(), p_cam.z(),
                    p_body.x(), p_body.y(), p_body.z(),
                    (state.rot_end * p_body + state.pos_end).x(),
                    (state.rot_end * p_body + state.pos_end).y(),
                    (state.rot_end * p_body + state.pos_end).z());
            }
            
            if (p_body.z() < stereo_cfg_.ground_filter) continue;

            Vector3d p_world = state.rot_end * p_body + state.pos_end;

            PointType pt;
            pt.x = p_world.x();
            pt.y = p_world.y();
            pt.z = p_world.z();

            float intensity = 0.0f;
            if (is_bgr) {
                Vec3b color = left_img.at<Vec3b>(v, u);
                intensity = (static_cast<float>(color[0]) + static_cast<float>(color[1]) + static_cast<float>(color[2])) / 3.0f;
            } else if (is_gray) {
                intensity = static_cast<float>(left_img.at<uchar>(v, u));
            }
            pt.intensity = intensity;

            cloud->points.push_back(pt);
        }
    }

    cloud->width = static_cast<uint32_t>(cloud->points.size());
    cloud->height = 1;
    cloud->is_dense = true;

    // Print point cloud statistics
    if (!cloud->empty()) {
        float minX = FLT_MAX, maxX = -FLT_MAX;
        float minY = FLT_MAX, maxY = -FLT_MAX;
        float minZ = FLT_MAX, maxZ = -FLT_MAX;
        float minI = FLT_MAX, maxI = -FLT_MAX;
        double sumX = 0, sumY = 0, sumZ = 0;
        
        for (const auto& pt : cloud->points) {
            minX = std::min(minX, pt.x);
            maxX = std::max(maxX, pt.x);
            minY = std::min(minY, pt.y);
            maxY = std::max(maxY, pt.y);
            minZ = std::min(minZ, pt.z);
            maxZ = std::max(maxZ, pt.z);
            minI = std::min(minI, pt.intensity);
            maxI = std::max(maxI, pt.intensity);
            sumX += pt.x;
            sumY += pt.y;
            sumZ += pt.z;
        }
        
        size_t n = cloud->points.size();
        RCLCPP_INFO(DownCamLogger(), "=== Point Cloud Stats ===");
        RCLCPP_INFO(DownCamLogger(), "  Total points: %zu", n);
        RCLCPP_INFO(DownCamLogger(), "  X range: [%.3f, %.3f] m, mean=%.3f m", minX, maxX, sumX / n);
        RCLCPP_INFO(DownCamLogger(), "  Y range: [%.3f, %.3f] m, mean=%.3f m", minY, maxY, sumY / n);
        RCLCPP_INFO(DownCamLogger(), "  Z range: [%.3f, %.3f] m, mean=%.3f m", minZ, maxZ, sumZ / n);
        RCLCPP_INFO(DownCamLogger(), "  Intensity range: [%.1f, %.1f]", minI, maxI);
        RCLCPP_INFO(DownCamLogger(), "  Bounding box: [%.2f, %.2f] x [%.2f, %.2f] x [%.2f, %.2f] m",
                 minX, maxX, minY, maxY, minZ, maxZ);
        RCLCPP_INFO(DownCamLogger(), "========================");
    }
}

void DownCamProcessor::depthToPointCloudCamera(const Mat& depth,
                                               const Mat& left_img,
                                               PointCloudXYZI::Ptr& cam_cloud) {
    if (!cam_cloud) return;
    cam_cloud->clear();
    cam_cloud->reserve(static_cast<size_t>(depth.rows) * static_cast<size_t>(depth.cols));

    const bool is_bgr = (left_img.type() == CV_8UC3);
    const bool is_gray = (left_img.type() == CV_8UC1);

    // 获取边缘去除后的ROI区域
    cv::Rect roi = getImageCropROI(depth.rows, depth.cols);

    for (int v = roi.y; v < roi.y + roi.height; v++) {
        for (int u = roi.x; u < roi.x + roi.width; u++) {
            float z = depth.at<float>(v, u);
            if (z <= stereo_cfg_.min_z || z >= stereo_cfg_.max_z) continue;

            Vector3d p_cam;
            if (cam_l_ != nullptr) {
                Eigen::Vector3d ray = cam_l_->cam2world(static_cast<double>(u), static_cast<double>(v));
                if (fabs(ray.z()) < 1e-6) continue;
                ray *= static_cast<double>(z) / ray.z();
                p_cam = ray;
            } else {
                float x_cam = (u - stereo_cfg_.cx) * z / stereo_cfg_.fx;
                float y_cam = (v - stereo_cfg_.cy) * z / stereo_cfg_.fy;
                p_cam = Vector3d(x_cam, y_cam, z);
            }

            PointType pt;
            pt.x = p_cam.x();
            pt.y = p_cam.y();
            pt.z = p_cam.z();

            float intensity = 0.0f;
            if (is_bgr) {
                Vec3b color = left_img.at<Vec3b>(v, u);
                intensity = (static_cast<float>(color[0]) + static_cast<float>(color[1]) + static_cast<float>(color[2])) / 3.0f;
            } else if (is_gray) {
                intensity = static_cast<float>(left_img.at<uchar>(v, u));
            }
            pt.intensity = intensity;

            cam_cloud->points.push_back(pt);
        }
    }
    cam_cloud->width = static_cast<uint32_t>(cam_cloud->points.size());
    cam_cloud->height = 1;
    cam_cloud->is_dense = true;
}

void DownCamProcessor::filterPointCloud(PointCloudXYZI::Ptr& cloud) {
    if (!cloud || cloud->empty()) return;

    try {
        // 步骤 0：检查并移除 NaN/Inf 点（防止 KD-tree 崩溃）
        bool has_nan = false;
        for (const auto& pt : cloud->points) {
            if (!std::isfinite(pt.x) || !std::isfinite(pt.y) || !std::isfinite(pt.z)) {
                has_nan = true;
                break;
            }
        }
        
        if (has_nan) {
            PointCloudXYZI::Ptr cloud_no_nan(new PointCloudXYZI);
            std::vector<int> indices;
            cloud->is_dense = false;
            pcl::removeNaNFromPointCloud(*cloud, *cloud_no_nan, indices);
            if (cloud_no_nan->empty()) {
                RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 5000, "filterPointCloud: all points are NaN");
                return;
            }
            cloud = cloud_no_nan;
        }

        // 步骤 1：体素下采样（如果配置）
        PointCloudXYZI::Ptr cloud_temp = cloud;
        
        if (stereo_cfg_.downsample_res > 0) {
            // 检查 leaf size 是否合理（避免整数溢出）
            float leaf_size = stereo_cfg_.downsample_res;
            if (leaf_size < 0.001f) {
                RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 5000, "Leaf size too small (%.6f), clamping to 0.001", leaf_size);
                leaf_size = 0.001f;
            }
            if (leaf_size > 1.0f) {
                RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 5000, "Leaf size too large (%.3f), clamping to 1.0", leaf_size);
                leaf_size = 1.0f;
            }
            
            try {
                PointCloudXYZI::Ptr cloud_voxel(new PointCloudXYZI);
                pcl::VoxelGrid<PointType> vg;
                vg.setInputCloud(cloud_temp);
                vg.setLeafSize(leaf_size, leaf_size, leaf_size);
                vg.filter(*cloud_voxel);
                
                if (!cloud_voxel->empty()) {
                    cloud_temp = cloud_voxel;
                } else {
                    RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 5000, "VoxelGrid produced empty cloud");
                    return;
                }
            } catch (const std::exception& e) {
                RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 5000, "VoxelGrid exception: %s", e.what());
                return;
            }
        }
        
        // 步骤 2：统计离群点移除（SOR）- 添加边界检查
    //     if (cloud_temp->empty() || cloud_temp->size() < 10) {
    //         RCLCPP_DEBUG_THROTTLE(DownCamLogger(), DownCamLogClock(), 5000, "Cloud too small for SOR filtering (%zu points)", cloud_temp->size());
    //         return;
    //     }

    //     int mean_k = std::max(5, std::min(static_cast<int>(cloud_temp->size()) / 10, 
    //                                       stereo_cfg_.ror_min_neighbors * 2));
        
    //     PointCloudXYZI::Ptr cloud_filtered(new PointCloudXYZI);
        
    //     try {
    //         pcl::StatisticalOutlierRemoval<PointType> sor;
    //         sor.setInputCloud(cloud_temp);
    //         sor.setMeanK(mean_k);
    //         sor.setStddevMulThresh(1.0);
    //         sor.filter(*cloud_filtered);
    //     } catch (const std::exception& e) {
    //         RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 5000, "SOR filtering exception: %s", e.what());
    //         return;
    //     }
        
    //     if (!cloud_filtered->empty()) {
    //         cloud_filtered->is_dense = true;
    //         cloud = cloud_filtered;
    //         RCLCPP_DEBUG_THROTTLE(DownCamLogger(), DownCamLogClock(), 5000, "DownCam: Filtered to %zu points", cloud->size());
    //     }
    } catch (const std::exception& e) {
        RCLCPP_ERROR(DownCamLogger(), "Exception in filterPointCloud: %s", e.what());
    }
}


void DownCamProcessor::process(const Mat& left_img,
                              const Mat& right_img,
                              const StatesGroup& current_state,
                              PointCloudXYZI::Ptr& output_cloud,
                              Mat *out_disp,
                              PointCloudXYZI::Ptr cam_cloud_out) {
    if (!is_initialized_) return;

    // Allow runtime toggling
    bool enable_pc = enable_pointcloud_;
    if (node_) node_->get_parameter(ros2_param::normalizeName("down_cam/enable_pointcloud"), enable_pc);
    enable_pointcloud_ = enable_pc;

    // 1) 视差计算：优先 foundation，失败则回退 SGBM
    Mat disp; // CV_32F (pixels)
    bool got_disp = false;

    auto tryFoundation = [&]() {
        if (!(use_foundation_ && foundation_)) return;

        // 保证是 BGR8
        Mat left_bgr = ensureBgr8(left_img);
        Mat right_bgr = ensureBgr8(right_img);

        const double request_time = node_ ? node_->now().seconds() : rclcpp::Clock().now().seconds();
        bool ok = foundation_->inferDisparity(left_bgr, right_bgr, request_time, disp);
        if (!ok) {
            RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 1000, "Foundation infer failed, disp empty");
            disp.release();
            return;
        }

        if (disp.type() != CV_32F) {
            disp.convertTo(disp, CV_32F);
            got_disp = true;
        } else {
            got_disp = !disp.empty();
        }
    };

    auto trySgbmFallback = [&]() {
        // --- SGBM fallback ---
        Mat left_gray = ensureGray8(left_img);
        Mat right_gray = ensureGray8(right_img);

        Mat disp_l_16s;
        try {
            sgbm_matcher_->compute(left_gray, right_gray, disp_l_16s);
        } catch (const cv::Exception& e) {
            RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 1000, "SGBM compute failed: %s", e.what());
            disp_l_16s.release();
        }

        // Optional: WLS filter (requires right matcher)
        Mat disp_r_16s;
        if (!disp_l_16s.empty() && (sgbm_cfg_.use_wls || sgbm_cfg_.use_lr_check) && right_matcher_) {
            try {
                right_matcher_->compute(right_gray, left_gray, disp_r_16s);
            } catch (const cv::Exception& e) {
                RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 1000, "Right matcher compute failed: %s", e.what());
                disp_r_16s.release();
            }
        }

        Mat disp_16s = disp_l_16s;
        if (!disp_l_16s.empty() && sgbm_cfg_.use_wls && wls_filter_ && !disp_r_16s.empty()) {
            try {
                Mat filtered_16s;
                wls_filter_->filter(disp_l_16s, left_gray, filtered_16s, disp_r_16s);
                disp_16s = filtered_16s;
            } catch (const cv::Exception& e) {
                RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 1000, "WLS filter failed: %s", e.what());
            }
        }

        if (disp_16s.empty()) return;

        disp_16s.convertTo(disp, CV_32F, 1.0 / 16.0);
        cv::threshold(disp, disp, 0.0, 0.0, cv::THRESH_TOZERO);

        // LR consistency check (simple): reject if |dL + dR(x-dL)| > lr_max_diff
        if (sgbm_cfg_.use_lr_check && !disp_r_16s.empty()) {
            Mat disp_r_f;
            disp_r_16s.convertTo(disp_r_f, CV_32F, 1.0 / 16.0);
            for (int y = 0; y < disp.rows; ++y) {
                float* dL = disp.ptr<float>(y);
                const float* dR = disp_r_f.ptr<float>(y);
                for (int x = 0; x < disp.cols; ++x) {
                    float dl = dL[x];
                    if (dl <= 1e-3f) continue;
                    int xr = static_cast<int>(std::lround(x - dl));
                    if (xr < 0 || xr >= disp.cols) {
                        dL[x] = 0.0f;
                        continue;
                    }
                    float dr = dR[xr];
                    if (std::fabs(dl + dr) > sgbm_cfg_.lr_max_diff) dL[x] = 0.0f;
                }
            }
        }

        // Optional bilateral smoothing on disparity
        if (sgbm_cfg_.use_bilateral) {
            Mat disp_bi;
            try {
                cv::bilateralFilter(disp, disp_bi,
                                    sgbm_cfg_.bilateral_d,
                                    sgbm_cfg_.bilateral_sigma_color,
                                    sgbm_cfg_.bilateral_sigma_space);
                disp = disp_bi;
            } catch (const cv::Exception& e) {
                RCLCPP_WARN_THROTTLE(DownCamLogger(), DownCamLogClock(), 1000, "Bilateral filter failed: %s", e.what());
            }
        }

        // Optional hole filling
        if (sgbm_cfg_.hole_fill_iterations > 0) {
            fillDisparityHoles(disp, sgbm_cfg_.hole_fill_iterations);
        }
    };

    tryFoundation();

    if (!got_disp) {
        trySgbmFallback();
    }

    // 2) 输出 disp
    if (out_disp) {
        if (!disp.empty()) *out_disp = disp.clone();
        else out_disp->release();
    }

    // DEBUG: Print disparity statistics
    if (!disp.empty()) {
        float minD = FLT_MAX, maxD = 0, sumD = 0;
        int validCount = 0;
        
        for (int y = 0; y < disp.rows; ++y) {
            const float* pD = disp.ptr<float>(y);
            for (int x = 0; x < disp.cols; ++x) {
                float d = pD[x];
                if (d > 1e-3f) {
                    minD = std::min(minD, d);
                    maxD = std::max(maxD, d);
                    sumD += d;
                    validCount++;
                }
            }
        }
        
        if (validCount > 0) {
            float meanD = sumD / static_cast<float>(validCount);
            RCLCPP_INFO(DownCamLogger(), "=== Disparity Stats ===");
            RCLCPP_INFO(DownCamLogger(), "  Range: min=%.3f max=%.3f mean=%.3f pixels",
                     minD, maxD, meanD);
            RCLCPP_INFO(DownCamLogger(), "  Valid: %d / %d (%.1f%%)",
                     validCount, disp.rows * disp.cols,
                     100.0 * validCount / (disp.rows * disp.cols));
            
            // Sample across image
            if (disp.rows > 0 && disp.cols > 0) {
                int cy = disp.rows / 2, cx = disp.cols / 2;
                float dc = disp.at<float>(cy, cx);
                float dl = (cx >= 20) ? disp.at<float>(cy, cx - 20) : -1.0f;
                float dr = (cx + 20 < disp.cols) ? disp.at<float>(cy, cx + 20) : -1.0f;
                float dt = (cy >= 20) ? disp.at<float>(cy - 20, cx) : -1.0f;
                float db = (cy + 20 < disp.rows) ? disp.at<float>(cy + 20, cx) : -1.0f;
                RCLCPP_INFO(DownCamLogger(), "  Samples: center=%.3f left=%.3f right=%.3f top=%.3f bottom=%.3f",
                         dc, dl, dr, dt, db);
            }
            RCLCPP_INFO(DownCamLogger(), "=======================");
        } else {
            RCLCPP_WARN(DownCamLogger(), "!!! Disparity computed but NO valid pixels !!!");
        }
    } else {
        RCLCPP_WARN(DownCamLogger(), "!!! Disparity is EMPTY (computation failed) !!!");
    }

    // 3) disp -> depth -> 点云
    if (!disp.empty() && enable_pointcloud_) {
        Mat depth;
        disparityToDepth(disp, depth);
        
        // Print depth statistics
        float minZ = FLT_MAX, maxZ = 0, sumZ = 0;
        int validDepthCount = 0;
        
        for (int y = 0; y < depth.rows; ++y) {
            const float* pZ = depth.ptr<float>(y);
            for (int x = 0; x < depth.cols; ++x) {
                float z = pZ[x];
                if (z > stereo_cfg_.min_z && z < stereo_cfg_.max_z) {
                    minZ = std::min(minZ, z);
                    maxZ = std::max(maxZ, z);
                    sumZ += z;
                    validDepthCount++;
                }
            }
        }
        
        if (validDepthCount > 0) {
            float meanZ = sumZ / static_cast<float>(validDepthCount);
            RCLCPP_INFO(DownCamLogger(), "=== Depth Stats ===");
            RCLCPP_INFO(DownCamLogger(), "  Range: min=%.3f max=%.3f mean=%.3f meters",
                     minZ, maxZ, meanZ);
            RCLCPP_INFO(DownCamLogger(), "  Valid: %d / %d (%.1f%%)",
                     validDepthCount, depth.rows * depth.cols,
                     100.0 * validDepthCount / (depth.rows * depth.cols));
            
            // Sample across image
            if (depth.rows > 0 && depth.cols > 0) {
                int cy = depth.rows / 2, cx = depth.cols / 2;
                float zc = depth.at<float>(cy, cx);
                float zl = (cx >= 20) ? depth.at<float>(cy, cx - 20) : -1.0f;
                float zr = (cx + 20 < depth.cols) ? depth.at<float>(cy, cx + 20) : -1.0f;
                float zt = (cy >= 20) ? depth.at<float>(cy - 20, cx) : -1.0f;
                float zb = (cy + 20 < depth.rows) ? depth.at<float>(cy + 20, cx) : -1.0f;
                RCLCPP_INFO(DownCamLogger(), "  Samples: center=%.3f left=%.3f right=%.3f top=%.3f bottom=%.3f m",
                         zc, zl, zr, zt, zb);
            }
            RCLCPP_INFO(DownCamLogger(), "==================");
        }
        
        depthToPointCloud(depth, left_img, current_state, output_cloud);
        filterPointCloud(output_cloud);
        if (cam_cloud_out) depthToPointCloudCamera(depth, left_img, cam_cloud_out);
    } else {
        if (output_cloud) output_cloud->clear();
        if (cam_cloud_out) cam_cloud_out->clear();
    }
}

void DownCamProcessor::generateMapPoints(const Mat& depth,
                                        const Mat& left_img,
                                        const StatesGroup& current_state,
                                        vector<pointWithVar>& output_points) {
    output_points.clear();
    output_points.reserve(static_cast<size_t>(depth.rows) * static_cast<size_t>(depth.cols));

    for (int v = 0; v < depth.rows; v++) {
        for (int u = 0; u < depth.cols; u++) {
            float z = depth.at<float>(v, u);
            if (z <= stereo_cfg_.min_z || z >= stereo_cfg_.max_z) continue;

            float x_cam = (u - stereo_cfg_.cx) * z / stereo_cfg_.fx;
            float y_cam = (v - stereo_cfg_.cy) * z / stereo_cfg_.fy;

            Vector3d p_cam(x_cam, y_cam, z);
            Vector3d p_body = stereo_cfg_.extR * p_cam + stereo_cfg_.extT;
            if (p_body.z() < stereo_cfg_.ground_filter) continue;
            Vector3d p_world = current_state.rot_end * p_body + current_state.pos_end;

            pointWithVar pv;
            pv.point_w = p_world;
            pv.point_b = p_body;
            pv.var = Matrix3d::Identity() * 0.01;
            output_points.push_back(pv);
        }
    }
}

void DownCamProcessor::rayCastVisualization(const Mat& depth, Mat& depth_vis) {
    double minDepth, maxDepth;
    minMaxLoc(depth, &minDepth, &maxDepth);
    
    float max_depth_vis = min(static_cast<float>(maxDepth), 5.0f);
    depth.convertTo(depth_vis, CV_8U, 255.0 / max_depth_vis);
    applyColorMap(depth_vis, depth_vis, COLORMAP_JET);
}

cv::Rect DownCamProcessor::getImageCropROI(int height, int width) const {
    if (!stereo_cfg_.enable_image_crop || stereo_cfg_.crop_border <= 0) {
        return cv::Rect(0, 0, width, height);
    }
    
    int crop = stereo_cfg_.crop_border;
    int x = std::max(0, crop);
    int y = std::max(0, crop);
    int w = std::max(1, width - 2 * crop);
    int h = std::max(1, height - 2 * crop);
    
    return cv::Rect(x, y, w, h);
}
