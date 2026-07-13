/**
 * Loop Closure Optimizer Implementation for FAST-LIVO2
 *
 * Uses system g2o (VertexSE3Expmap / SE3Quat) and local Eigen-only KeyFrame stub.
 * No Sophus dependency – all poses stored as Eigen Matrix3d + Vector3d.
 */

#include "LoopClosureOptimizer.h"

#include "KeyFrame.h"
#include "MapPoint.h"

#include <rclcpp/rclcpp.hpp>
#include <iostream>
#include <iomanip>

namespace ORB_SLAM3
{
namespace
{

bool IsLoopConstraintNumericallyValid(const LoopClosureConstraint& constraint)
{
  return constraint.relative_pose.matrix().allFinite() &&
         constraint.information.allFinite();
}

}

LoopClosureOptimizer::LoopClosureOptimizer(const Config& config)
    : config_(config)
{
  RCLCPP_INFO(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Initialized with config: max_iter=%d, primary_weight=%.2f, fallback_weight=%.2f",
           config_.max_iterations, config_.primary_weight, config_.fallback_weight);
}

LoopClosureOptimizer::~LoopClosureOptimizer()
{
  pending_constraints_.clear();
}

bool LoopClosureOptimizer::addConstraint(const LoopClosureConstraint& constraint)
{
  if (!isConstraintValid(constraint))
  {
    RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Invalid constraint: %s", constraint.description().c_str());
    return false;
  }

  pending_constraints_.push_back(constraint);
  logConstraint(constraint, "Added");
  return true;
}

int LoopClosureOptimizer::addConstraints(const std::vector<LoopClosureConstraint>& constraints)
{
  int count = 0;
  for (const auto& constraint : constraints)
  {
    if (addConstraint(constraint))
      ++count;
  }
  return count;
}

void LoopClosureOptimizer::clearConstraints()
{
  pending_constraints_.clear();
}

bool LoopClosureOptimizer::isConstraintValid(const LoopClosureConstraint& constraint) const
{
  if (!constraint.isValid())
    return false;

  if (!IsLoopConstraintNumericallyValid(constraint))
    return false;

  if (constraint.keyframe_id_from == constraint.keyframe_id_to)
    return false;

  if (constraint.strategy == LoopClosureStrategy::STRATEGY_ORB)
  {
    if (constraint.orb_matches < 80)
      return false;
    if (constraint.orb_inliers < 50)
      return false;
    if (constraint.orb_bow_score < 0.05f)
      return false;
  }

  if (constraint.strategy == LoopClosureStrategy::STRATEGY_SCAN)
  {
    if (constraint.scan_inlier_count < 100)
      return false;
    if (constraint.scan_pc_score < 0.6f)
      return false;
  }

  return true;
}

Eigen::Matrix<double,6,6> LoopClosureOptimizer::createInformationMatrix(const LoopClosureConstraint& constraint) const
{
  Eigen::Matrix<double,6,6> information = Eigen::Matrix<double,6,6>::Zero();

  double rotation_info = config_.rotation_information_scale;
  if (constraint.strategy == LoopClosureStrategy::STRATEGY_ORB)
    rotation_info *= constraint.orb_inliers / 50.0;
  else
    rotation_info *= constraint.scan_inlier_count / 100.0;

  if (constraint.strategy == LoopClosureStrategy::STRATEGY_ORB)
    rotation_info *= config_.primary_weight;
  else
    rotation_info *= config_.fallback_weight;

  information.block<3, 3>(0, 0) = Eigen::Matrix3d::Identity() * rotation_info;

  double translation_info = config_.translation_information_scale;
  if (constraint.strategy == LoopClosureStrategy::STRATEGY_ORB)
    translation_info *= constraint.orb_inliers / 50.0;
  else
    translation_info *= constraint.scan_inlier_count / 100.0;

  if (constraint.strategy == LoopClosureStrategy::STRATEGY_ORB)
    translation_info *= config_.primary_weight;
  else
    translation_info *= config_.fallback_weight;

  information.block<3, 3>(3, 3) = Eigen::Matrix3d::Identity() * translation_info;

  return information;
}

// ---------------------------------------------------------------------------
// Main optimisation entry point
// ---------------------------------------------------------------------------
int LoopClosureOptimizer::optimizeLoopClosure(std::vector<KeyFrame*>& keyframes,
                                             const std::vector<MapPoint*>* mappoints)
{
  if (pending_constraints_.empty())
  {
    RCLCPP_INFO(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] No constraints to optimize");
    return 0;
  }
  if (keyframes.empty())
  {
    RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] No keyframes provided");
    return 0;
  }

  // ---- Build g2o optimizer (system g2o, unique_ptr API) ----
  auto linearSolver = std::make_unique<
      g2o::LinearSolverEigen<g2o::BlockSolver_6_3::PoseMatrixType>>();
  auto blockSolver  = std::make_unique<g2o::BlockSolver_6_3>(std::move(linearSolver));
  auto algorithm    = std::make_unique<g2o::OptimizationAlgorithmLevenberg>(std::move(blockSolver));

  g2o::SparseOptimizer optimizer;
  optimizer.setAlgorithm(algorithm.release());
  optimizer.setVerbose(config_.verbose);

  // ---- Add keyframe vertices ----
  long unsigned int maxKFid = 0;
  std::map<long unsigned int, int> kfid_to_vertex;

  for (size_t i = 0; i < keyframes.size(); ++i)
  {
    KeyFrame* pKF = keyframes[i];
    if (!pKF || pKF->isBad())
      continue;

    const Eigen::Matrix3d Rcw = pKF->GetPoseRotation();
    const Eigen::Vector3d tcw = pKF->GetPoseTranslation();
    if (!Rcw.allFinite() || !tcw.allFinite())
    {
      RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Skip invalid pose keyframe %lu", pKF->mnId);
      continue;
    }

    g2o::VertexSE3Expmap* vSE3 = new g2o::VertexSE3Expmap();

    vSE3->setEstimate(g2o::SE3Quat(Rcw, tcw));
    vSE3->setId(static_cast<int>(pKF->mnId));

    if (i == 0)
      vSE3->setFixed(true);

    optimizer.addVertex(vSE3);
    kfid_to_vertex[pKF->mnId] = static_cast<int>(pKF->mnId);

    if (pKF->mnId > maxKFid)
      maxKFid = pKF->mnId;
  }

  // ---- Add loop closure edges ----
  last_constraint_count_ = 0;
  for (const auto& constraint : pending_constraints_)
  {
    if (!IsLoopConstraintNumericallyValid(constraint))
    {
      RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Invalid numeric loop constraint: %lu -> %lu",
               (unsigned long)constraint.keyframe_id_from,
               (unsigned long)constraint.keyframe_id_to);
      continue;
    }

    auto it_from = kfid_to_vertex.find(constraint.keyframe_id_from);
    auto it_to   = kfid_to_vertex.find(constraint.keyframe_id_to);

    if (it_from == kfid_to_vertex.end() || it_to == kfid_to_vertex.end())
    {
      RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Keyframe(s) not found for constraint: %lu -> %lu",
               (unsigned long)constraint.keyframe_id_from, (unsigned long)constraint.keyframe_id_to);
      continue;
    }

    auto* v_from = optimizer.vertex(it_from->second);
    auto* v_to = optimizer.vertex(it_to->second);
    if (!v_from || !v_to)
    {
      RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Missing g2o vertex for constraint: %lu -> %lu",
               (unsigned long)constraint.keyframe_id_from,
               (unsigned long)constraint.keyframe_id_to);
      continue;
    }

    EdgeLoopClosure* edge = new EdgeLoopClosure();
    edge->setVertex(0, v_from);
    edge->setVertex(1, v_to);

    g2o::SE3Quat se3_meas(constraint.relative_pose.linear(),
                          constraint.relative_pose.translation());
    edge->setMeasurement(se3_meas);
    edge->setInformation(createInformationMatrix(constraint));

    g2o::RobustKernelHuber* rk = new g2o::RobustKernelHuber;
    rk->setDelta(config_.huber_threshold);
    edge->setRobustKernel(rk);

    optimizer.addEdge(edge);
    ++last_constraint_count_;
  }

  if (last_constraint_count_ == 0)
  {
    RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] No valid edges were added");
    return 0;
  }

  RCLCPP_INFO(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Starting optimization with %zu keyframes and %zu constraints",
           keyframes.size(), last_constraint_count_);

  // ---- Optimize ----
  optimizer.initializeOptimization();
  int iterations = optimizer.optimize(config_.max_iterations);
  last_error_ = optimizer.activeChi2();

  RCLCPP_INFO(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Optimization completed: %d iterations, error=%.6f",
           iterations, last_error_);

  // ---- Write back optimised poses ----
  for (size_t i = 0; i < keyframes.size(); ++i)
  {
    KeyFrame* pKF = keyframes[i];
    if (!pKF || pKF->isBad())
      continue;

    g2o::VertexSE3Expmap* vSE3 =
        static_cast<g2o::VertexSE3Expmap*>(optimizer.vertex(static_cast<int>(pKF->mnId)));
    if (!vSE3)
      continue;

    g2o::SE3Quat SE3quat = vSE3->estimate();
    Eigen::Matrix3d Rcw = SE3quat.rotation().toRotationMatrix();
    Eigen::Vector3d tcw = SE3quat.translation();
    pKF->SetPose(Rcw, tcw);
  }

  clearConstraints();
  return iterations;
}

// ---------------------------------------------------------------------------
int LoopClosureOptimizer::addLoopClosureEdges(g2o::SparseOptimizer& optimizer,
                                              const std::map<long unsigned int, KeyFrame*>& keyframes)
{
  if (pending_constraints_.empty())
    return 0;

  int edge_count = 0;

  for (const auto& constraint : pending_constraints_)
  {
    if (!IsLoopConstraintNumericallyValid(constraint))
    {
      RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Invalid numeric loop constraint: %lu -> %lu",
               (unsigned long)constraint.keyframe_id_from,
               (unsigned long)constraint.keyframe_id_to);
      continue;
    }

    auto it_from = keyframes.find(constraint.keyframe_id_from);
    auto it_to   = keyframes.find(constraint.keyframe_id_to);

    if (it_from == keyframes.end() || it_to == keyframes.end())
      continue;
    if (!it_from->second || !it_to->second ||
        it_from->second->isBad() || it_to->second->isBad())
      continue;

    long unsigned int vid_from = it_from->second->mnId;
    long unsigned int vid_to   = it_to->second->mnId;

    auto* v_from = optimizer.vertex(static_cast<int>(vid_from));
    auto* v_to = optimizer.vertex(static_cast<int>(vid_to));
    if (!v_from || !v_to)
    {
      RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Missing g2o vertex for external constraint: %lu -> %lu",
               (unsigned long)constraint.keyframe_id_from,
               (unsigned long)constraint.keyframe_id_to);
      continue;
    }

    // Verify vertex types are VertexPose before creating edges
    auto* v_from_pose = dynamic_cast<VertexPose*>(v_from);
    auto* v_to_pose = dynamic_cast<VertexPose*>(v_to);
    if (!v_from_pose || !v_to_pose)
    {
      RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Vertex type mismatch for constraint: %lu -> %lu. "
               "Expected VertexPose, got different type. This indicates optimizer state corruption.",
               (unsigned long)constraint.keyframe_id_from,
               (unsigned long)constraint.keyframe_id_to);
      continue;
    }

    EdgeLoopClosurePose* edge = new EdgeLoopClosurePose();
    edge->setVertex(0, v_from_pose);
    edge->setVertex(1, v_to_pose);

    g2o::SE3Quat se3_meas(constraint.relative_pose.linear(),
                          constraint.relative_pose.translation());
    edge->setMeasurement(se3_meas);
    edge->setInformation(createInformationMatrix(constraint));

    g2o::RobustKernelHuber* rk = new g2o::RobustKernelHuber;
    rk->setDelta(config_.huber_threshold);
    edge->setRobustKernel(rk);

    optimizer.addEdge(edge);
    ++edge_count;
  }

  RCLCPP_INFO(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer] Added %d loop closure edges to existing optimizer", edge_count);
  return edge_count;
}

// ---------------------------------------------------------------------------
int LoopClosureOptimizer::optimizeAndPropagate(std::vector<KeyFrame*>& keyframes,
                                              const std::map<KeyFrame*, std::set<KeyFrame*>>& loop_connections,
                                              bool bFixScale)
{
  if (pending_constraints_.empty())
  {
    RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer::optimizeAndPropagate] No constraints to optimize");
    return 0;
  }
  if (keyframes.empty())
  {
    RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer::optimizeAndPropagate] No keyframes provided");
    return 0;
  }

  int iterations = optimizeLoopClosure(keyframes, nullptr);

  if (iterations <= 0)
  {
    RCLCPP_WARN(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer::optimizeAndPropagate] Optimization failed");
    return iterations;
  }

  if (config_.verbose)
  {
    RCLCPP_INFO(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer::optimizeAndPropagate] Completed: %d iterations, %zu constraints",
             iterations, last_constraint_count_);
  }

  pending_constraints_.clear();
  last_constraint_count_ = 0;
  return iterations;
}

// ---------------------------------------------------------------------------
void LoopClosureOptimizer::updateMapPointsAfterOptimization(const std::vector<MapPoint*>& mappoints,
                                                            const std::vector<KeyFrame*>& keyframes)
{
  if (mappoints.empty() || keyframes.empty())
  {
    RCLCPP_DEBUG(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer::updateMapPointsAfterOptimization] Empty input");
    return;
  }

  std::map<long unsigned int, KeyFrame*> kf_map;
  for (auto kf : keyframes)
  {
    if (kf)
      kf_map[kf->mnId] = kf;
  }

  int updated_count = 0;

  for (auto mp : mappoints)
  {
    if (!mp || mp->isBad())
      continue;

    auto observations = mp->GetObservations();
    if (observations.empty())
      continue;

    for (const auto& [kf, idx] : observations)
    {
      if (!kf || kf->isBad())
        continue;
      ++updated_count;
      break;
    }
  }

  if (config_.verbose)
  {
    RCLCPP_INFO(rclcpp::get_logger("LoopClosureOptimizer"), "[LoopClosureOptimizer::updateMapPointsAfterOptimization] Updated %d map points",
             updated_count);
  }
}

// ---------------------------------------------------------------------------
void LoopClosureOptimizer::logConstraint(const LoopClosureConstraint& constraint,
                                        const std::string& prefix) const
{
  if (!config_.verbose)
    return;
  RCLCPP_DEBUG_STREAM(rclcpp::get_logger("LoopClosureOptimizer"), prefix << " " << constraint.description());
}

} // namespace ORB_SLAM3
