/*
This file is part of FAST-LIVO2.

Loop detection module inspired by the general ORB-SLAM3 place recognition pipeline
(ORB features -> candidate retrieval -> geometric verification), but implemented
from scratch for this repository.
*/

#ifndef FAST_LIVO_LOOP_DETECTOR_H_
#define FAST_LIVO_LOOP_DETECTOR_H_

#include <opencv2/core.hpp>
#include <opencv2/features2d.hpp>

#include "ORBVocabulary.h"

#include <deque>
#include <unordered_map>
#include <string>
#include <utility>
#include <vector>
#include <memory>

struct LoopDetectorParams
{
  int orb_nfeatures = 1500;
  float orb_scaleFactor = 1.2f;
  int orb_nlevels = 8;

  // Database management
  int max_keyframes = 2000;
  int min_kf_separation = 30; // do not match against the most recent N keyframes

  // Vocabulary file path (txt or bin format)
  // If empty, uses fallback hashing (slower candidate retrieval)
  std::string vocab_file = "";
  
  // "BoW-like" hashing vocabulary (used as fallback if vocab_file is empty)
  int num_words = 4096;
  int top_n_candidates = 10;
  float min_bow_score = 0.05f;

  // Descriptor matching + geometric verification
  float ratio_test = 0.75f;
  int min_match_count = 80;
  int min_inliers = 50;
  double ransac_reproj_th = 1.5; // pixels
  double ransac_conf = 0.999;

  // Temporal consistency (like ORB-SLAM's "consistent candidates" idea)
  int temporal_window = 3;
  int temporal_hits = 2;
};

struct LoopResult
{
  bool detected = false;
  int current_id = -1;
  int matched_id = -1;

  float bow_score = 0.0f;
  int matches = 0;
  int inliers = 0;

  cv::Mat F; // Fundamental matrix (3x3) for the accepted candidate
};

class LoopDetector
{
public:
  explicit LoopDetector(const LoopDetectorParams &params = LoopDetectorParams());

  void reset();

  // Adds the keyframe to the internal database; also runs loop query against previous keyframes.
  // Input image can be BGR or grayscale; it will be internally converted to grayscale.
  bool addKeyframeAndDetect(const cv::Mat &img, double timestamp, LoopResult &result);

  int keyframeCount() const;

private:
  struct KeyframeEntry
  {
    int id = -1;
    double timestamp = 0.0;

    std::vector<cv::KeyPoint> keypoints;
    cv::Mat descriptors; // Nx32 CV_8U

    // BoW vector (real vocabulary or hashed fallback)
    BowVector bow;
  };

private:
  cv::Mat toGray(const cv::Mat &img) const;

	  BowVector computeBow(const cv::Mat &descriptors) const;
	  static float bowDot(const BowVector &a, const BowVector &b);
	  void addToInvertedIndex(int db_index, const BowVector &bow);
	  void rebuildInvertedIndex();

	  void extractORB(const cv::Mat &gray, std::vector<cv::KeyPoint> &keypoints, cv::Mat &descriptors);

  bool geometricVerify(const KeyframeEntry &cand,
                       const std::vector<cv::KeyPoint> &cur_kps,
                       const cv::Mat &cur_desc,
                       LoopResult &result) const;

  bool temporalConsistent(int matched_id);

private:
  LoopDetectorParams params_;

  // ORB extractor is created in .cc to avoid including heavy headers here
  cv::Ptr<cv::Feature2D> orb_;
  
  // ORB vocabulary for place recognition
  std::unique_ptr<ORBVocabulary> vocabulary_;
  bool use_vocabulary_ = false;

	  int next_kf_id_ = 0;
	  std::vector<KeyframeEntry> db_;
	  std::unordered_map<size_t, std::vector<std::pair<int, float>>> inverted_index_;

	  std::deque<int> recent_best_ids_;
  int last_accepted_loop_id_ = -1;
};

#endif // FAST_LIVO_LOOP_DETECTOR_H_
