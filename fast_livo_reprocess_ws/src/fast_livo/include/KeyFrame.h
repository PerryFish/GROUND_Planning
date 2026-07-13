/**
 * KeyFrame.h  —  Minimal stub for FAST-LIVO2 pose-graph optimisation
 *
 * Lightweight interface – no Sophus, no pangolin, no DBoW2.
 * Stores pose as Rwb (body rotation in world) + twb (body position in world) in double precision.
 * This pose comes directly from the LIO filter output (_state.rot_end, _state.pos_end).
 */

#ifndef FAST_LIVO2_KEYFRAME_STUB_H
#define FAST_LIVO2_KEYFRAME_STUB_H

#include <Eigen/Core>
#include <Eigen/Geometry>
#include <mutex>

namespace ORB_SLAM3
{

class MapPoint;

class KeyFrame
{
public:
    EIGEN_MAKE_ALIGNED_OPERATOR_NEW

    KeyFrame() : mnId(0), mbBad(false) {}

    // ---- Pose: Twb (body in world) stored as Rwb + twb ----
    // These come directly from LIO filter: _state.rot_end, _state.pos_end

    void SetPose(const Eigen::Matrix3d& Rwb, const Eigen::Vector3d& twb)
    {
        std::unique_lock<std::mutex> lock(mMutexPose);
        Rwb_ = Rwb;
        twb_ = twb;
    }

    void GetPose(Eigen::Matrix3d& Rwb, Eigen::Vector3d& twb) const
    {
        std::unique_lock<std::mutex> lock(mMutexPose);
        Rwb = Rwb_;
        twb = twb_;
    }

    Eigen::Quaterniond GetPoseQuaternion() const
    {
        std::unique_lock<std::mutex> lock(mMutexPose);
        return Eigen::Quaterniond(Rwb_);
    }

    Eigen::Vector3d GetPoseTranslation() const
    {
        std::unique_lock<std::mutex> lock(mMutexPose);
        return twb_;
    }

    Eigen::Matrix3d GetPoseRotation() const
    {
        std::unique_lock<std::mutex> lock(mMutexPose);
        return Rwb_;
    }

    // ---- IMU body-frame helpers ----

    Eigen::Vector3d GetImuPosition() const
    {
        std::unique_lock<std::mutex> lock(mMutexPose);
        return twb_;
    }

    Eigen::Matrix3d GetImuRotation() const
    {
        std::unique_lock<std::mutex> lock(mMutexPose);
        return Rwb_;
    }

    // ---- Bad-flag ----

    bool isBad()
    {
        std::unique_lock<std::mutex> lock(mMutexConnections);
        return mbBad;
    }

    void SetBadFlag()
    {
        std::unique_lock<std::mutex> lock(mMutexConnections);
        mbBad = true;
    }

    // ---- Comparison functor ----
    struct lId
    {
        bool operator()(const KeyFrame* pKF1, const KeyFrame* pKF2) const
        {
            return pKF1->mnId < pKF2->mnId;
        }
    };

    // ---- Public data ----
    long unsigned int mnId;

protected:
    // Body-frame pose (from LIO filter output)
    Eigen::Matrix3d Rwb_ = Eigen::Matrix3d::Identity();
    Eigen::Vector3d twb_ = Eigen::Vector3d::Zero();

    bool mbBad;

    mutable std::mutex mMutexPose;
    std::mutex mMutexConnections;
};

}  // namespace ORB_SLAM3

#endif  // FAST_LIVO2_KEYFRAME_STUB_H
