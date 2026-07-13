/**
 * Optimizer_SimpleInterface.cpp
 * 
 * Implementation of simplified FAST-LIVO2 optimization interface
 * 
 * This module implements the new PoseGraphOptimizer-based static interface
 * defined in Optimizer.h.
 */

#include "Optimizer.h"

namespace ORB_SLAM3
{

// Initialize static member
std::unique_ptr<PoseGraphOptimizer> Optimizer::s_optimizer = nullptr;

int Optimizer::OptimizePoseGraph(std::vector<KeyFrame*>& keyframes,
                                const std::vector<MapPoint*>* mappoints,
                                int max_iterations, bool verbose)
{
    // Create or reconfigure optimizer if needed
    static bool initialized = false;
    if (!initialized || !s_optimizer)
    {
        PoseGraphOptimizer::Config cfg;
        cfg.max_iterations = max_iterations;
        cfg.verbose = verbose;
        s_optimizer = std::make_unique<PoseGraphOptimizer>(cfg);
        initialized = true;
    }
    else
    {
        s_optimizer->setVerbose(verbose);
    }

    return s_optimizer->optimize(keyframes, mappoints);
}

bool Optimizer::AddGNSSConstraint(long unsigned int keyframe_id, const Eigen::Vector3d& position,
                                 const Eigen::Matrix3d& covariance, int signal_quality)
{
    if (!s_optimizer)
    {
        s_optimizer = std::make_unique<PoseGraphOptimizer>();
    }

    return s_optimizer->addGNSSConstraint(keyframe_id, position, covariance, signal_quality);
}

bool Optimizer::AddLoopConstraint(const LoopClosureConstraint& constraint)
{
    if (!s_optimizer)
    {
        s_optimizer = std::make_unique<PoseGraphOptimizer>();
    }

    return s_optimizer->addLoopConstraint(constraint);
}

void Optimizer::ClearConstraints()
{
    if (s_optimizer)
    {
        s_optimizer->clearConstraints();
    }
}

size_t Optimizer::GetConstraintCount()
{
    if (!s_optimizer)
    {
        return 0;
    }

    return s_optimizer->constraintCount();
}

}  // namespace ORB_SLAM3
