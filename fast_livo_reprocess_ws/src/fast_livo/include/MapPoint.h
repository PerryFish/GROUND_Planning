/**
 * MapPoint.h  —  Minimal stub for FAST-LIVO2 pose-graph optimisation
 *
 * Lightweight interface extracted from ORB-SLAM3.
 * Only exposes members used by LoopClosureOptimizer and PoseGraphOptimizer.
 */

#ifndef FAST_LIVO2_MAPPOINT_STUB_H
#define FAST_LIVO2_MAPPOINT_STUB_H

#include <Eigen/Core>
#include <map>
#include <tuple>
#include <mutex>

namespace ORB_SLAM3
{

class KeyFrame;

class MapPoint
{
public:
    EIGEN_MAKE_ALIGNED_OPERATOR_NEW

    MapPoint() : mnId(0), mbBad(false) {}

    // ---------- World position ----------
    void SetWorldPos(const Eigen::Vector3f& Pos)
    {
        std::unique_lock<std::mutex> lock(mMutexPos);
        mWorldPos = Pos;
    }

    Eigen::Vector3f GetWorldPos()
    {
        std::unique_lock<std::mutex> lock(mMutexPos);
        return mWorldPos;
    }

    // ---------- Observations ----------
    std::map<KeyFrame*, std::tuple<int, int>> GetObservations()
    {
        std::unique_lock<std::mutex> lock(mMutexFeatures);
        return mObservations;
    }

    // ---------- Bad flag ----------
    void SetBadFlag()
    {
        std::unique_lock<std::mutex> lock(mMutexFeatures);
        mbBad = true;
    }

    bool isBad()
    {
        std::unique_lock<std::mutex> lock(mMutexFeatures);
        return mbBad;
    }

    // ---------- Public data ----------
    long unsigned int mnId;

protected:
    Eigen::Vector3f mWorldPos{Eigen::Vector3f::Zero()};
    std::map<KeyFrame*, std::tuple<int, int>> mObservations;
    bool mbBad;

    std::mutex mMutexPos;
    std::mutex mMutexFeatures;
};

}  // namespace ORB_SLAM3

#endif  // FAST_LIVO2_MAPPOINT_STUB_H
