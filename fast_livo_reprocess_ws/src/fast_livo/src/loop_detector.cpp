#include "loop_detector.h"

#include <rclcpp/rclcpp.hpp>
#include <opencv2/calib3d.hpp>
#include <opencv2/features2d.hpp>
#include <opencv2/imgproc.hpp>

#include <algorithm>
#include <cmath>
#include <cctype>
#include <cstdint>
#include <string>
#include <unordered_map>

namespace {

// FNV-1a 32-bit hash for 32-byte ORB descriptor
inline uint32_t fnv1a_32(const uint8_t *data, size_t len)
{
  uint32_t h = 2166136261u;
  for (size_t i = 0; i < len; ++i)
  {
    h ^= static_cast<uint32_t>(data[i]);
    h *= 16777619u;
  }
  return h;
}

inline bool HasTxtExtension(std::string path)
{
  std::transform(path.begin(), path.end(), path.begin(),
                 [](unsigned char c) { return static_cast<char>(std::tolower(c)); });
  return path.size() >= 4 && path.substr(path.size() - 4) == ".txt";
}

} // namespace

LoopDetector::LoopDetector(const LoopDetectorParams &params) : params_(params)
{
  orb_ = cv::ORB::create(params_.orb_nfeatures,
                         params_.orb_scaleFactor,
                         params_.orb_nlevels);
  
  // Try to load ORB vocabulary
  if (!params_.vocab_file.empty())
  {
    vocabulary_.reset(new ORBVocabulary());
    
    // ORB-SLAM ORBvoc.txt is a text vocabulary tree. Do not pass it through
    // the simple binary descriptor loader first, or it can be misread as a
    // huge flat descriptor table and make word lookup catastrophically slow.
    const bool is_txt_vocab = HasTxtExtension(params_.vocab_file);
    if (is_txt_vocab && vocabulary_->loadFromTextFile(params_.vocab_file))
    {
      use_vocabulary_ = true;
      RCLCPP_WARN(rclcpp::get_logger("LoopDetector"), "[LoopDetector] Loaded ORB vocabulary (text) from %s", params_.vocab_file.c_str());
    }
    else if (!is_txt_vocab && vocabulary_->loadFromBinaryFile(params_.vocab_file))
    {
      use_vocabulary_ = true;
      RCLCPP_WARN(rclcpp::get_logger("LoopDetector"), "[LoopDetector] Loaded ORB vocabulary (binary) from %s", params_.vocab_file.c_str());
    }
    else if (vocabulary_->loadFromTextFile(params_.vocab_file))
    {
      use_vocabulary_ = true;
      RCLCPP_WARN(rclcpp::get_logger("LoopDetector"), "[LoopDetector] Loaded ORB vocabulary (text) from %s", params_.vocab_file.c_str());
    }
    else
    {
      RCLCPP_WARN(rclcpp::get_logger("LoopDetector"), "[LoopDetector] Failed to load vocabulary from %s, using fallback hash method", params_.vocab_file.c_str());
      use_vocabulary_ = false;
    }
  }
  else
  {
    RCLCPP_INFO(rclcpp::get_logger("LoopDetector"), "[LoopDetector] No vocabulary file specified, using fallback hash method. (Slower candidate retrieval)");
    use_vocabulary_ = false;
  }
}

void LoopDetector::reset()
{
  db_.clear();
  inverted_index_.clear();
  recent_best_ids_.clear();
  next_kf_id_ = 0;
  last_accepted_loop_id_ = -1;
}

int LoopDetector::keyframeCount() const
{
  return static_cast<int>(db_.size());
}

cv::Mat LoopDetector::toGray(const cv::Mat &img) const
{
  if (img.empty()) return cv::Mat();
  if (img.type() == CV_8UC1) return img;
  cv::Mat gray;
  if (img.channels() == 3)
  {
    cv::cvtColor(img, gray, cv::COLOR_BGR2GRAY);
  }
  else if (img.channels() == 4)
  {
    cv::cvtColor(img, gray, cv::COLOR_BGRA2GRAY);
  }
  else
  {
    img.convertTo(gray, CV_8U);
  }
  return gray;
}

void LoopDetector::extractORB(const cv::Mat &gray, std::vector<cv::KeyPoint> &keypoints, cv::Mat &descriptors)
{
  keypoints.clear();
  descriptors.release();
  if (gray.empty()) return;
  orb_->detectAndCompute(gray, cv::noArray(), keypoints, descriptors);
}

BowVector LoopDetector::computeBow(const cv::Mat &descriptors) const
{
  BowVector bow;
  
  if (use_vocabulary_ && vocabulary_)
  {
    // Use real ORB vocabulary
    FeatureVector fv;
    vocabulary_->transform(descriptors, bow, fv);
  }
  else
  {
    // Fallback: hash-based BoW
    std::unordered_map<int, float> counts;
    counts.reserve(static_cast<size_t>(descriptors.rows));

    if (!descriptors.empty() && descriptors.type() == CV_8U && descriptors.cols == 32)
    {
      for (int i = 0; i < descriptors.rows; ++i)
      {
        const uint8_t *d = descriptors.ptr<uint8_t>(i);
        const uint32_t h = fnv1a_32(d, 32);
        const int word_id = static_cast<int>(h % static_cast<uint32_t>(params_.num_words));
        counts[word_id] += 1.0f;
      }
    }

    // Convert to sparse vector with L2 normalization
    const float invN = 1.0f / std::max(1, descriptors.rows);
    float l2 = 0.0f;
    std::map<size_t, float> bow_map;
    
    for (const auto &kv : counts)
    {
      const float tf = kv.second * invN;
      bow_map[kv.first] = tf;
      l2 += tf * tf;
    }
    
    l2 = std::sqrt(std::max(l2, 1e-12f));
    for (auto &p : bow_map) p.second /= l2;
    
    bow.assign(bow_map.begin(), bow_map.end());
  }
  
  return bow;
}

float LoopDetector::bowDot(const BowVector &a, const BowVector &b)
{
  // Both are sorted by word_id
  size_t ia = 0, ib = 0;
  float dot = 0.0f;
  while (ia < a.size() && ib < b.size())
  {
    const int wa = a[ia].first;
    const int wb = b[ib].first;
    if (wa == wb)
    {
      dot += a[ia].second * b[ib].second;
      ++ia;
      ++ib;
    }
    else if (wa < wb)
    {
      ++ia;
    }
    else
    {
      ++ib;
    }
  }
  return dot;}

void LoopDetector::addToInvertedIndex(int db_index, const BowVector &bow)
{
  if (db_index < 0) return;
  for (const auto &word : bow)
  {
    inverted_index_[word.first].push_back({db_index, word.second});
  }
}

void LoopDetector::rebuildInvertedIndex()
{
  inverted_index_.clear();
  for (int i = 0; i < static_cast<int>(db_.size()); ++i)
  {
    addToInvertedIndex(i, db_[i].bow);
  }
}

bool LoopDetector::geometricVerify(const KeyframeEntry &cand,
                                  const std::vector<cv::KeyPoint> &cur_kps,
                                  const cv::Mat &cur_desc,
                                  LoopResult &result) const
{
  result.matches = 0;
  result.inliers = 0;
  result.F.release();

  if (cand.descriptors.empty() || cur_desc.empty()) return false;

  cv::BFMatcher matcher(cv::NORM_HAMMING, false);
  std::vector<std::vector<cv::DMatch>> knn;
  matcher.knnMatch(cur_desc, cand.descriptors, knn, 2);

  std::vector<cv::DMatch> good;
  good.reserve(knn.size());
  for (const auto &m : knn)
  {
    if (m.size() < 2) continue;
    if (m[0].distance < params_.ratio_test * m[1].distance) good.push_back(m[0]);
  }

  result.matches = static_cast<int>(good.size());
  if (result.matches < params_.min_match_count) return false;

  std::vector<cv::Point2f> pts1, pts2;
  pts1.reserve(good.size());
  pts2.reserve(good.size());

  for (const auto &dm : good)
  {
    pts1.push_back(cur_kps[dm.queryIdx].pt);
    pts2.push_back(cand.keypoints[dm.trainIdx].pt);
  }

  std::vector<uint8_t> inlier_mask;
  cv::Mat F = cv::findFundamentalMat(pts1, pts2, cv::FM_RANSAC,
                                     params_.ransac_reproj_th, params_.ransac_conf, inlier_mask);
  if (F.empty() || F.rows != 3 || F.cols != 3) return false;

  int inliers = 0;
  for (uint8_t v : inlier_mask) if (v) ++inliers;

  result.inliers = inliers;
  if (inliers < params_.min_inliers) return false;

  result.F = F;
  return true;
}

bool LoopDetector::temporalConsistent(int matched_id)
{
  recent_best_ids_.push_back(matched_id);
  while (static_cast<int>(recent_best_ids_.size()) > params_.temporal_window)
    recent_best_ids_.pop_front();

  int hits = 0;
  for (int id : recent_best_ids_) if (id == matched_id) ++hits;
  return hits >= params_.temporal_hits;
}

bool LoopDetector::addKeyframeAndDetect(const cv::Mat &img, double timestamp, LoopResult &result)
{
  result = LoopResult();

  const cv::Mat gray = toGray(img);
  std::vector<cv::KeyPoint> kps;
  cv::Mat desc;
  extractORB(gray, kps, desc);

  KeyframeEntry cur;
  cur.id = next_kf_id_;
  cur.timestamp = timestamp;
  cur.keypoints = kps;
  cur.descriptors = desc;
  cur.bow = computeBow(desc);

  result.current_id = cur.id;

  // Query database (exclude the most recent min_kf_separation entries)
  const int n_db = static_cast<int>(db_.size());
  const int max_idx = std::max(0, n_db - params_.min_kf_separation);

  struct ScoredCand {
    int idx;
    int id;
    float score;
  };

  std::unordered_map<int, float> candidate_scores;
  candidate_scores.reserve(cur.bow.size() * 8);

  if (!cur.bow.empty())
  {
    // ORB-SLAM-style inverted index query: only score keyframes sharing
    // visual words with the current keyframe instead of scanning the whole DB.
    for (const auto &word : cur.bow)
    {
      auto inv_it = inverted_index_.find(word.first);
      if (inv_it == inverted_index_.end()) continue;

      for (const auto &entry : inv_it->second)
      {
        const int db_index = entry.first;
        if (db_index < 0 || db_index >= max_idx) continue;
        candidate_scores[db_index] += word.second * entry.second;
      }
    }
  }

  std::vector<ScoredCand> scored;
  scored.reserve(candidate_scores.size());
  for (const auto &kv : candidate_scores)
  {
    const int i = kv.first;
    const float s = kv.second;
    if (s >= params_.min_bow_score && i >= 0 && i < max_idx)
    {
      scored.push_back({i, db_[i].id, s});
    }
  }

  std::partial_sort(scored.begin(),
                    scored.begin() + std::min(static_cast<int>(scored.size()), params_.top_n_candidates),
                    scored.end(),
                    [](const ScoredCand &a, const ScoredCand &b) { return a.score > b.score; });

  const int n_take = std::min(static_cast<int>(scored.size()), params_.top_n_candidates);

  int best_id = -1;
  float best_bow = 0.0f;
  int best_inliers = 0;
  int best_matches = 0;
  cv::Mat bestF;

  for (int j = 0; j < n_take; ++j)
  {
    const auto &sc = scored[j];
    const auto &cand = db_[sc.idx];

    LoopResult tmp;
    if (!geometricVerify(cand, cur.keypoints, cur.descriptors, tmp))
      continue;

    if (tmp.inliers > best_inliers)
    {
      best_inliers = tmp.inliers;
      best_matches = tmp.matches;
      best_id = cand.id;
      best_bow = sc.score;
      bestF = tmp.F;
    }
  }

  if (best_id >= 0)
  {
    const bool ok_temporal = temporalConsistent(best_id);
    const bool not_repeated = (best_id != last_accepted_loop_id_);

    if (ok_temporal && not_repeated)
    {
      result.detected = true;
      result.matched_id = best_id;
      result.bow_score = best_bow;
      result.inliers = best_inliers;
      result.matches = best_matches;
      result.F = bestF;
      last_accepted_loop_id_ = best_id;
    }
    else
    {
      result.detected = false;
      result.matched_id = best_id; // still report the best candidate
      result.bow_score = best_bow;
      result.inliers = best_inliers;
      result.matches = best_matches;
      result.F = bestF;
    }
  }

  // Add to DB
  db_.push_back(std::move(cur));
  addToInvertedIndex(static_cast<int>(db_.size()) - 1, db_.back().bow);
  ++next_kf_id_;

  if (params_.max_keyframes > 0 && static_cast<int>(db_.size()) > params_.max_keyframes)
  {
    // Keep IDs stable; drop the oldest entries
    const int overflow = static_cast<int>(db_.size()) - params_.max_keyframes;
    db_.erase(db_.begin(), db_.begin() + overflow);
    rebuildInvertedIndex();
  }

  return result.detected;
}
