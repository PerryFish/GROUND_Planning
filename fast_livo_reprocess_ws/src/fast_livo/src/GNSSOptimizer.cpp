/**
 * GNSSOptimizer.cpp
 *
 * Uses system g2o + local Eigen-only KeyFrame stub.
 */

#include "GNSSOptimizer.h"

#include "KeyFrame.h"

#include <rclcpp/rclcpp.hpp>
#include <iomanip>

namespace ORB_SLAM3
{

GNSSOptimizer::GNSSOptimizer()
    : GNSSOptimizer(Config{})
{
}

GNSSOptimizer::GNSSOptimizer(const Config& config)
    : config_(config)
{
    RCLCPP_INFO(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] Initialized with max_iterations=%d, outlier_threshold=%.2f, "
             "information_scale=%.1f",
             config_.max_iterations, config_.outlier_threshold, config_.information_scale);
}

GNSSOptimizer::~GNSSOptimizer()
{
    pending_constraints_.clear();
}

bool GNSSOptimizer::addConstraint(const GNSSConstraint& constraint)
{
    if (!isConstraintValid(constraint))
    {
        RCLCPP_WARN(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] Invalid constraint for keyframe %lu", constraint.keyframe_id);
        return false;
    }

    pending_constraints_.push_back(constraint);
    logConstraint(constraint, "Added");
    return true;
}

int GNSSOptimizer::addConstraints(const std::vector<GNSSConstraint>& constraints)
{
    int count = 0;
    for (const auto& constraint : constraints)
    {
        if (addConstraint(constraint))
            ++count;
    }
    return count;
}

bool GNSSOptimizer::isConstraintValid(const GNSSConstraint& constraint) const
{
    if (constraint.keyframe_id == 0 || constraint.keyframe_id == ULONG_MAX)
        return false;
    if (!constraint.position.allFinite())
        return false;
    if (constraint.covariance.determinant() <= 0)
        return false;
    if (constraint.signal_quality < 0 || constraint.signal_quality > 100)
        return false;
    return true;
}

Eigen::Matrix3d GNSSOptimizer::createInformationMatrix(const GNSSConstraint& constraint) const
{
    Eigen::Matrix3d information = constraint.covariance.inverse();
    information *= config_.information_scale;
    double quality_factor = constraint.signal_quality / 100.0;
    information *= quality_factor;
    return information;
}

void GNSSOptimizer::logConstraint(const GNSSConstraint& constraint, const std::string& prefix) const
{
    if (!config_.verbose)
        return;
    RCLCPP_INFO(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] %s constraint: KF=%lu, pos=(%.3f, %.3f, %.3f), quality=%d%%",
             prefix.c_str(), constraint.keyframe_id, constraint.position.x(), constraint.position.y(),
             constraint.position.z(), constraint.signal_quality);
}

int GNSSOptimizer::optimize(std::vector<KeyFrame*>& keyframes)
{
    if (pending_constraints_.empty())
    {
        RCLCPP_WARN(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] No constraints to optimize");
        return 0;
    }

    // ---- Build optimizer (system g2o, unique_ptr API) ----
    auto linear_solver = std::make_unique<
        g2o::LinearSolverEigen<g2o::BlockSolver_6_3::PoseMatrixType>>();
    auto block_solver = std::make_unique<g2o::BlockSolver_6_3>(std::move(linear_solver));
    auto solver = std::make_unique<g2o::OptimizationAlgorithmLevenberg>(std::move(block_solver));

    g2o::SparseOptimizer optimizer;
    optimizer.setAlgorithm(solver.release());

    // Build keyframe map
    std::map<long unsigned int, KeyFrame*> kf_map;
    for (auto kf : keyframes)
    {
        if (kf && !kf->isBad())
            kf_map[kf->mnId] = kf;
    }

    // Add vertices (VertexPose)
    for (auto& kf : keyframes)
    {
        if (!kf || kf->isBad())
            continue;

        Eigen::Matrix3d R;
        Eigen::Vector3d t;
        kf->GetPose(R, t);
        if (!R.allFinite() || !t.allFinite())
        {
            RCLCPP_WARN(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] Skip keyframe %lu with invalid pose", kf->mnId);
            continue;
        }

        auto vertex = new VertexPose(kf);
        vertex->setId(static_cast<int>(kf->mnId));
        vertex->setFixed(false);
        optimizer.addVertex(vertex);
    }

    // Add GNSS edges
    int edge_count = 0;
    for (const auto& constraint : pending_constraints_)
    {
        auto it = kf_map.find(constraint.keyframe_id);
        if (it == kf_map.end())
        {
            RCLCPP_WARN(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] Keyframe %lu not found", constraint.keyframe_id);
            continue;
        }

        auto* vertex = optimizer.vertex(static_cast<int>(constraint.keyframe_id));
        if (!vertex)
        {
            RCLCPP_WARN(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] Vertex %lu not found", constraint.keyframe_id);
            continue;
        }

        auto edge = new EdgeGNSSPosition(constraint.position);
        edge->setId(1000 + edge_count);
        edge->setVertex(0, vertex);
        edge->setInformation(createInformationMatrix(constraint));

        if (config_.use_robust_kernel)
        {
            auto kernel = new g2o::RobustKernelCauchy();
            kernel->setDelta(config_.outlier_threshold);
            edge->setRobustKernel(kernel);
        }

        optimizer.addEdge(edge);
        edge_count++;
    }

    if (edge_count == 0)
    {
        RCLCPP_WARN(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] No valid edges created");
        return 0;
    }

    // Optimize
    optimizer.initializeOptimization();
    int iterations = optimizer.optimize(config_.max_iterations);

    // Extract results – write back to KeyFrame using Eigen (R, t)
    last_error_ = optimizer.chi2();
    for (auto& kf : keyframes)
    {
        if (!kf || kf->isBad())
            continue;

        auto vertex = dynamic_cast<VertexPose*>(optimizer.vertex(static_cast<int>(kf->mnId)));
        if (vertex)
        {
            const auto& pose = vertex->estimate();
            // KeyFramePose stores Rwb, twb (body → world, multi-sensor fused pose).
            // KeyFrame::SetPose expects Rcw, tcw (world → camera).
            // For our stub they are the same reference frame, so:
            Eigen::Matrix3d Rcw = pose.Rwb;
            Eigen::Vector3d tcw = pose.twb;
            kf->SetPose(Rcw, tcw);
        }
    }

    if (config_.verbose)
    {
        RCLCPP_INFO(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] Optimization completed: iterations=%d, chi2=%.3f, edges=%d",
                 iterations, last_error_, edge_count);
    }

    return iterations;
}

int GNSSOptimizer::addEdges(g2o::SparseOptimizer& optimizer,
                           const std::map<long unsigned int, KeyFrame*>& keyframes)
{
    int edge_count = 0;

    for (const auto& constraint : pending_constraints_)
    {
        auto it = keyframes.find(constraint.keyframe_id);
        if (it == keyframes.end())
        {
            if (config_.verbose)
                RCLCPP_WARN(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] Keyframe %lu not found in optimizer", constraint.keyframe_id);
            continue;
        }

        auto vertex = optimizer.vertex(static_cast<int>(constraint.keyframe_id));
        if (!vertex)
        {
            if (config_.verbose)
                RCLCPP_WARN(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] Vertex %lu not in optimizer", constraint.keyframe_id);
            continue;
        }

        auto edge = new EdgeGNSSPosition(constraint.position);
        edge->setId(10000 + edge_count);
        edge->setVertex(0, vertex);
        edge->setInformation(createInformationMatrix(constraint));

        if (config_.use_robust_kernel)
        {
            auto kernel = new g2o::RobustKernelCauchy();
            kernel->setDelta(config_.outlier_threshold);
            edge->setRobustKernel(kernel);
        }

        optimizer.addEdge(edge);
        edge_count++;
    }

    if (config_.verbose)
    {
        RCLCPP_INFO(rclcpp::get_logger("GNSSOptimizer"), "[GNSSOptimizer] Added %d GNSS edges to external optimizer", edge_count);
    }

    return edge_count;
}

}  // namespace ORB_SLAM3
