/**
 * File: ORBVocabulary.h
 *
 * Simplified ORB Vocabulary and inverse index for loop closure place recognition.
 * Based on ORB-SLAM3 structure but self-contained to avoid full DBoW2 dependency.
 */

#ifndef ORBVOCABULARY_H
#define ORBVOCABULARY_H

#include <opencv2/core.hpp>
#include <string>
#include <vector>
#include <unordered_map>
#include <map>

typedef std::vector<std::pair<size_t, float>> BowVector;
typedef std::vector<std::pair<size_t, std::vector<unsigned int>>> FeatureVector;

class ORBVocabulary
{
public:
  ORBVocabulary();

  /**
   * Loads the vocabulary from a text file.
   * Expected format (one line per word in vocabulary):
   *   word_id descriptor_32_bytes_in_hex_or_binary
   * Or a simplified single descriptor per line.
   */
  bool loadFromTextFile(const std::string &filename);

  /**
   * Loads vocabulary from a binary file.
   * Binary format: [uint32_t num_words] [32 bytes per word descriptor]
   */
  bool loadFromBinaryFile(const std::string &filename);

  /**
   * Transforms a set of ORB descriptors into BowVector and FeatureVector.
   * BowVector: sparse word tf-idf vector
   * FeatureVector: mapping of words to descriptor indices
   */
  void transform(const cv::Mat &descriptors, BowVector &bow, FeatureVector &fv);

  /**
   * Returns the size (number of words) in the vocabulary.
   */
  size_t size() const { return m_descriptors.size(); }

  /**
   * Checks if vocabulary is loaded.
   */
  bool isLoaded() const { return m_descriptors.size() > 0; }

private:
  struct Node
  {
    int parent = -1;
    bool is_leaf = false;
    int word_id = -1;
    cv::Mat descriptor;
    float weight = 1.0f;
    std::vector<int> children;
  };

  std::vector<Node> m_nodes;          // DBoW2/ORB-SLAM style vocabulary tree
  std::vector<cv::Mat> m_descriptors;  // vocab words (each is a 32-byte ORB descriptor)
  std::vector<float> m_idf;             // IDF weights per word
  
  /**
   * Finds the nearest vocabulary word (using Hamming distance) for a descriptor.
   */
  int searchWord(const cv::Mat &descriptor) const;
};

#endif // ORBVOCABULARY_H
