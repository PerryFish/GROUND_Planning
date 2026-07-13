/**
 * PoseGraphOptimizer.cpp
 * 
 * Implementation of joint pose-graph optimizer for FAST-LIVO2
 */

#include "PoseGraphOptimizer.h"

#include "KeyFrame.h"
#include "MapPoint.h"

#include <algorithm>
#include <chrono>
#include <iomanip>
#include <rclcpp/rclcpp.hpp>
#include <set>

namespace ORB_SLAM3
{

PoseGraphOptimizer::PoseGraphOptimizer()
    : PoseGraphOptimizer(Config{})
{
}

PoseGraphOptimizer::PoseGraphOptimizer(const Config& config)
    : config_(config)
{
    // Initialize component optimizers

    // GNSS Optimizer
    GNSSOptimizer::Config gnss_cfg;
    gnss_cfg.max_iterations = config.max_iterations;
    gnss_cfg.information_scale = config.gnss_information_scale;
    gnss_cfg.outlier_threshold = config.gnss_outlier_threshold;
    gnss_cfg.use_robust_kernel = config.use_robust_kernels;
    gnss_cfg.verbose = config.verbose;
    gnss_optimizer_ = std::make_unique<GNSSOptimizer>(gnss_cfg);

    // Loop Closure Optimizer
    LoopClosureOptimizer::Config loop_cfg;
    loop_cfg.max_iterations = config.max_iterations;
    loop_cfg.rotation_information_scale = config.loop_rotation_scale;
    loop_cfg.translation_information_scale = config.loop_translation_scale;
    loop_cfg.verbose = config.verbose;
    loop_optimizer_ = std::make_unique<LoopClosureOptimizer>(loop_cfg);

    RCLCPP_INFO(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Initialized: max_iter=%d, verbose=%d", config.max_iterations,
             config.verbose);
}

PoseGraphOptimizer::~PoseGraphOptimizer()
{
    clearConstraints();
}

bool PoseGraphOptimizer::addGNSSConstraint(long unsigned int keyframe_id,
                                          const Eigen::Vector3d& position,
                                          const Eigen::Matrix3d& covariance,
                                          int signal_quality)
{
    GNSSConstraint constraint(keyframe_id, position, covariance);
    constraint.signal_quality = signal_quality;
    return gnss_optimizer_->addConstraint(constraint);
}

int PoseGraphOptimizer::addGNSSConstraints(const std::vector<GNSSConstraint>& constraints)
{
    return gnss_optimizer_->addConstraints(constraints);
}

bool PoseGraphOptimizer::addLoopConstraint(const LoopClosureConstraint& constraint)
{
    return loop_optimizer_->addConstraint(constraint);
}

int PoseGraphOptimizer::addLoopConstraints(const std::vector<LoopClosureConstraint>& constraints)
{
    return loop_optimizer_->addConstraints(constraints);
}

size_t PoseGraphOptimizer::constraintCount() const
{
    return gnssConstraintCount() + loopConstraintCount();
}

size_t PoseGraphOptimizer::gnssConstraintCount() const
{
    return gnss_optimizer_->constraintCount();
}

size_t PoseGraphOptimizer::loopConstraintCount() const
{
    return loop_optimizer_->constraintCount();
}

void PoseGraphOptimizer::clearConstraints()
{
    gnss_optimizer_->clearConstraints();
    loop_optimizer_->clearConstraints();
}

int PoseGraphOptimizer::optimize(std::vector<KeyFrame*>& keyframes,
                                const std::vector<MapPoint*>* mappoints)
{
    std::set<long unsigned int> fixed_keyframe_ids;
    return optimizeKeyframeSet(keyframes, fixed_keyframe_ids, mappoints);
}

int PoseGraphOptimizer::optimizeKeyframeSet(std::vector<KeyFrame*>& keyframes,
                                           const std::set<long unsigned int>& fixed_keyframe_ids,
                                           const std::vector<MapPoint*>* mappoints)
{
    size_t total_constraints = constraintCount();

    if (keyframes.empty())
    {
        RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] No keyframes to optimize");
        return 0;
    }

    if (total_constraints == 0)
    {
        RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] No GNSS or loop constraints to optimize");
        return 0;
    }

    std::vector<KeyFrame*> valid_keyframes;
    valid_keyframes.reserve(keyframes.size());
    for (auto kf : keyframes)
    {
        if (!kf || kf->isBad())
            continue;

        Eigen::Matrix3d R;
        Eigen::Vector3d t;
        kf->GetPose(R, t);
        if (!R.allFinite() || !t.allFinite())
        {
            RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Skip keyframe %lu with invalid pose", kf->mnId);
            continue;
        }

        valid_keyframes.push_back(kf);
    }

    if (valid_keyframes.empty())
    {
        RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] No valid keyframes to optimize");
        return 0;
    }

    // Create g2o optimizer
    typedef g2o::BlockSolver_6_3 BlockSolver;
    typedef g2o::LinearSolverEigen<BlockSolver::PoseMatrixType> LinearSolver;

    auto linear_solver = std::make_unique<LinearSolver>();
    auto block_solver = std::make_unique<BlockSolver>(std::move(linear_solver));
    auto solver = std::make_unique<g2o::OptimizationAlgorithmLevenberg>(std::move(block_solver));

    g2o::SparseOptimizer optimizer;
    optimizer.setAlgorithm(solver.release());

    long unsigned int first_keyframe_id = valid_keyframes.front()->mnId;
    for (auto kf : valid_keyframes)
    {
        first_keyframe_id = std::min(first_keyframe_id, kf->mnId);
    }
    const bool fix_first_keyframe = gnssConstraintCount() == 0;

    // Add vertices for all keyframes
    for (auto kf : valid_keyframes)
    {
        auto vertex = new VertexPose(kf);
        vertex->setId(kf->mnId);
        const bool fixed_by_anchor = fix_first_keyframe && kf->mnId == first_keyframe_id;
        const bool fixed_by_window =
            fixed_keyframe_ids.find(kf->mnId) != fixed_keyframe_ids.end();
        vertex->setFixed(fixed_by_anchor || fixed_by_window);
        optimizer.addVertex(vertex);
    }

    // Build keyframe map
    std::map<long unsigned int, KeyFrame*> kf_map;
    for (auto kf : valid_keyframes)
    {
        kf_map[kf->mnId] = kf;
    }

    // Add edges from all constraint types
    last_edge_count_ = 0;
    last_edge_count_ += addOdometryEdges(optimizer, valid_keyframes);
    last_edge_count_ += gnss_optimizer_->addEdges(optimizer, kf_map);
    last_edge_count_ += loop_optimizer_->addLoopClosureEdges(optimizer, kf_map);

    if (last_edge_count_ == 0)
    {
        RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] No valid edges created");
        return 0;
    }

    if (last_edge_count_ < static_cast<size_t>(config_.min_constraints_to_optimize))
    {
        RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Insufficient edges (%zu) to optimize (minimum: %d)",
                 last_edge_count_, config_.min_constraints_to_optimize);
        return 0;
    }

    const auto optimize_start = std::chrono::steady_clock::now();

    if (config_.verbose)
    {
        RCLCPP_INFO(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Starting optimization with %lu vertices and %zu edges",
                 keyframes.size(), last_edge_count_);
    }

    // Perform optimization
    int iterations = performOptimization(optimizer, valid_keyframes);

    // Update results
    updateKeyframePoses(optimizer, valid_keyframes);
    if (mappoints)
    {
        updateMapPointsAfterOptimization(mappoints, valid_keyframes);
    }

    // Clear constraints after optimization
    clearConstraints();

    const double optimize_time_ms =
        std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - optimize_start).count();

    if (config_.timing_log_en)
    {
        RCLCPP_INFO(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer][Timing] total=%.2f ms, vertices=%zu, edges=%zu, "
                 "fixed=%zu, iterations=%d, chi2=%.3f",
                 optimize_time_ms, valid_keyframes.size(), last_edge_count_,
                 fixed_keyframe_ids.size(), iterations, last_error_);
    }

    if (config_.verbose)
    {
        RCLCPP_INFO(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Optimization completed: iterations=%d, chi2=%.3f",
                 iterations, last_error_);
    }

    return iterations;
}

int PoseGraphOptimizer::optimizeIncremental(std::vector<KeyFrame*>& keyframes,
                                           const std::vector<long unsigned int>& recently_added_ids,
                                           const std::vector<MapPoint*>* mappoints)
{
    if (recently_added_ids.empty() || config_.incremental_keyframe_window <= 0)
    {
        return optimize(keyframes, mappoints);
    }

    std::vector<KeyFrame*> ordered_keyframes;
    ordered_keyframes.reserve(keyframes.size());
    for (auto kf : keyframes)
    {
        if (kf && !kf->isBad())
            ordered_keyframes.push_back(kf);
    }

    if (ordered_keyframes.empty())
    {
        RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] No valid keyframes for incremental optimization");
        return 0;
    }

    std::sort(ordered_keyframes.begin(), ordered_keyframes.end(),
              [](const KeyFrame* lhs, const KeyFrame* rhs)
              {
                  return lhs->mnId < rhs->mnId;
              });

    std::map<long unsigned int, size_t> id_to_index;
    for (size_t i = 0; i < ordered_keyframes.size(); ++i)
    {
        id_to_index[ordered_keyframes[i]->mnId] = i;
    }

    std::set<size_t> selected_indices;
    std::set<long unsigned int> recent_id_set(recently_added_ids.begin(),
                                              recently_added_ids.end());
    const int window = config_.incremental_keyframe_window;

    for (long unsigned int id : recently_added_ids)
    {
        auto it = id_to_index.find(id);
        if (it == id_to_index.end())
            continue;

        const int center = static_cast<int>(it->second);
        const int begin = std::max(0, center - window);
        const int end = std::min(static_cast<int>(ordered_keyframes.size()) - 1,
                                 center + window);
        for (int i = begin; i <= end; ++i)
        {
            selected_indices.insert(static_cast<size_t>(i));
        }
    }

    if (selected_indices.empty())
    {
        RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Incremental ids do not match existing keyframes");
        return 0;
    }

    if (selected_indices.size() == ordered_keyframes.size())
    {
        if (config_.verbose)
        {
            RCLCPP_INFO(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Incremental window covers all %zu keyframes; "
                     "running full optimization", ordered_keyframes.size());
        }
        return optimize(keyframes, mappoints);
    }

    std::vector<KeyFrame*> local_keyframes;
    local_keyframes.reserve(selected_indices.size());
    for (size_t index : selected_indices)
    {
        local_keyframes.push_back(ordered_keyframes[index]);
    }

    std::set<long unsigned int> fixed_keyframe_ids;
    for (size_t index : selected_indices)
    {
        const bool left_outside =
            index > 0 && selected_indices.find(index - 1) == selected_indices.end();
        const bool right_outside =
            index + 1 < ordered_keyframes.size() &&
            selected_indices.find(index + 1) == selected_indices.end();
        const long unsigned int id = ordered_keyframes[index]->mnId;

        if ((left_outside || right_outside) &&
            recent_id_set.find(id) == recent_id_set.end())
        {
            fixed_keyframe_ids.insert(id);
        }
    }

    if (config_.verbose)
    {
        RCLCPP_INFO(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Incremental optimization: selected=%zu/%zu, "
                 "fixed_boundary=%zu, recent_ids=%zu",
                 local_keyframes.size(), ordered_keyframes.size(),
                 fixed_keyframe_ids.size(), recently_added_ids.size());
    }

    return optimizeKeyframeSet(local_keyframes, fixed_keyframe_ids, mappoints);
}

int PoseGraphOptimizer::performOptimization(g2o::SparseOptimizer& optimizer,
                                           const std::vector<KeyFrame*>& keyframes)
{
    optimizer.initializeOptimization();

    int iterations = optimizer.optimize(config_.max_iterations);
    last_error_ = optimizer.chi2();

    return iterations;
}

Eigen::Matrix<double, 6, 6> PoseGraphOptimizer::createOdometryInformation() const
{
    Eigen::Matrix<double, 6, 6> information = Eigen::Matrix<double, 6, 6>::Zero();
    information.block<3, 3>(0, 0) =
        Eigen::Matrix3d::Identity() * config_.odom_rotation_scale;
    information.block<3, 3>(3, 3) =
        Eigen::Matrix3d::Identity() * config_.odom_translation_scale;
    return information;
}

int PoseGraphOptimizer::addOdometryEdges(g2o::SparseOptimizer& optimizer,
                                        const std::vector<KeyFrame*>& keyframes)
{
    if (!config_.add_odometry_edges || keyframes.size() < 2)
        return 0;

    std::vector<KeyFrame*> ordered_keyframes;
    ordered_keyframes.reserve(keyframes.size());
    for (auto kf : keyframes)
    {
        if (kf && !kf->isBad())
            ordered_keyframes.push_back(kf);
    }

    std::sort(ordered_keyframes.begin(), ordered_keyframes.end(),
              [](const KeyFrame* lhs, const KeyFrame* rhs)
              {
                  return lhs->mnId < rhs->mnId;
              });

    int edge_count = 0;
    const auto information = createOdometryInformation();

    for (size_t i = 1; i < ordered_keyframes.size(); ++i)
    {
        KeyFrame* prev = ordered_keyframes[i - 1];
        KeyFrame* curr = ordered_keyframes[i];

        auto* v_prev = optimizer.vertex(static_cast<int>(prev->mnId));
        auto* v_curr = optimizer.vertex(static_cast<int>(curr->mnId));
        if (!v_prev || !v_curr)
            continue;

        Eigen::Matrix3d R_prev, R_curr;
        Eigen::Vector3d t_prev, t_curr;
        prev->GetPose(R_prev, t_prev);
        curr->GetPose(R_curr, t_curr);

        Eigen::Isometry3d relative = Eigen::Isometry3d::Identity();
        relative.linear() = R_prev.transpose() * R_curr;
        relative.translation() = R_prev.transpose() * (t_curr - t_prev);

        auto edge = new EdgeRelativePose(relative);
        edge->setId(20000 + edge_count);
        edge->setVertex(0, v_prev);
        edge->setVertex(1, v_curr);
        edge->setInformation(information);
        optimizer.addEdge(edge);
        ++edge_count;
    }

    if (config_.verbose)
    {
        RCLCPP_INFO(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Added %d adjacent odometry edges", edge_count);
    }

    return edge_count;
}

void PoseGraphOptimizer::updateKeyframePoses(g2o::SparseOptimizer& optimizer,
                                            std::vector<KeyFrame*>& keyframes)
{
    for (auto kf : keyframes)
    {
        if (!kf || kf->isBad())
            continue;

        auto vertex = dynamic_cast<VertexPose*>(optimizer.vertex(static_cast<int>(kf->mnId)));
        if (!vertex)
        {
            RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Failed to find vertex for keyframe %lu", kf->mnId);
            continue;
        }

        const auto& pose = vertex->estimate();
        // KeyFramePose stores Rwb (body rotation in world), twb (body position in world)
        // This is consistent with KeyFrame::SetPose which expects Rwb, twb
        // (from the LIO filter output: _state.rot_end, _state.pos_end)
        Eigen::Matrix3d Rwb = pose.Rwb;
        Eigen::Vector3d twb = pose.twb;

        // Verify poses are finite before updating
        if (!Rwb.allFinite() || !twb.allFinite())
        {
            RCLCPP_WARN(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Non-finite pose for keyframe %lu, skipping update", kf->mnId);
            continue;
        }

        kf->SetPose(Rwb, twb);
    }
}

void PoseGraphOptimizer::updateMapPointsAfterOptimization(
    const std::vector<MapPoint*>* mappoints, const std::vector<KeyFrame*>& keyframes)
{
    if (!mappoints || mappoints->empty())
        return;

    // For each map point, recalculate world coordinates based on new keyframe poses
    // This ensures consistency after pose optimization
    int updated_count = 0;
    for (auto mp : *mappoints)
    {
        if (!mp || mp->isBad())
            continue;

        // Recompute world position from any valid observation
        auto observations = mp->GetObservations();
        if (observations.empty())
            continue;

        // Use the first valid observation to get reference keyframe
        auto it = observations.begin();
        while (it != observations.end())
        {
            KeyFrame* kf = it->first;
            if (!kf || kf->isBad())
            {
                ++it;
                continue;
            }

            auto [keypoint_idx, camera_idx] = it->second;
            if (keypoint_idx < 0)
            {
                ++it;
                continue;
            }

            // Get keyframe pose (Rwb, twb - body in world frame)
            Eigen::Matrix3d Rwb;
            Eigen::Vector3d twb;
            kf->GetPose(Rwb, twb);

            // Note: GetObservations() returns map<KeyFrame*, tuple<keypoint_idx, camera_idx>>
            // The MapPoint world position update would require access to:
            // 1. The keypoint descriptor from the keyframe's feature list
            // 2. Unprojection using camera intrinsics to get 3D position in camera frame
            // 3. Transformation to world frame: P_w = Rwb * P_c + twb
            //
            // For now this is a placeholder. The full implementation requires:
            // - KeyFrame interface for accessing keypoints and camera models
            // - Camera unprojection methods
            // This should be implemented when MapPoint-KeyFrame integration is complete

            ++updated_count;
            break;  // Use first valid observation
        }
    }

    if (config_.verbose && updated_count > 0)
    {
        RCLCPP_INFO(rclcpp::get_logger("PoseGraphOptimizer"), "[PoseGraphOptimizer] Processed %d map points for position updates after optimization",
                 updated_count);
    }
}

}  // namespace ORB_SLAM3
