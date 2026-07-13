/**
 * File: ORBVocabulary.cpp
 *
 * Simplified ORB Vocabulary implementation.
 */

#include "ORBVocabulary.h"
#include <fstream>
#include <sstream>
#include <algorithm>
#include <cmath>
#include <iostream>
#include <limits>

ORBVocabulary::ORBVocabulary() {}

bool ORBVocabulary::loadFromTextFile(const std::string &filename)
{
  std::ifstream f(filename);
  if (!f.is_open())
  {
    std::cerr << "[ORBVocabulary] Failed to open text file: " << filename << std::endl;
    return false;
  }

  m_descriptors.clear();
  m_idf.clear();
  m_nodes.clear();
  m_nodes.emplace_back(); // Root node. ORB-SLAM text files omit it from the saved node list.

  std::string line;
  int k = 0;
  int L = 0;
  int scoring = 0;
  int weighting = 0;
  if (!std::getline(f, line))
  {
    std::cerr << "[ORBVocabulary] Empty text file: " << filename << std::endl;
    return false;
  }
  {
    std::istringstream header(line);
    header >> k >> L >> scoring >> weighting;
    if (!header || k <= 0 || L <= 0)
    {
      std::cerr << "[ORBVocabulary] Invalid ORB vocabulary header: " << line << std::endl;
      return false;
    }
  }

  while (std::getline(f, line))
  {
    if (line.empty() || line[0] == '#') continue;

    std::istringstream iss(line);
    int parent_id = -1;
    int is_leaf = 0;
    if (!(iss >> parent_id >> is_leaf))
    {
      continue;
    }

    if (parent_id < 0 || parent_id >= static_cast<int>(m_nodes.size()))
    {
      std::cerr << "[ORBVocabulary] Invalid parent id " << parent_id
                << " for node " << m_nodes.size() << std::endl;
      continue;
    }

    cv::Mat descriptor(1, 32, CV_8U);
    for (int i = 0; i < 32; ++i)
    {
      int byte_value = 0;
      if (!(iss >> byte_value))
      {
        descriptor.release();
        break;
      }
      descriptor.at<uint8_t>(0, i) = static_cast<uint8_t>(byte_value);
    }
    if (descriptor.empty()) continue;

    float weight = 1.0f;
    iss >> weight;

    Node node;
    node.parent = parent_id;
    node.is_leaf = (is_leaf != 0);
    node.descriptor = descriptor;
    node.weight = std::isfinite(weight) ? weight : 1.0f;
    if (node.is_leaf)
    {
      node.word_id = static_cast<int>(m_descriptors.size());
      m_descriptors.push_back(descriptor);
      m_idf.push_back(node.weight);
    }

    const int node_id = static_cast<int>(m_nodes.size());
    m_nodes[parent_id].children.push_back(node_id);
    m_nodes.push_back(std::move(node));
  }

  f.close();

  if (m_idf.size() != m_descriptors.size())
  {
    m_idf.resize(m_descriptors.size(), 1.0f);
  }

  std::cout << "[ORBVocabulary] Loaded " << m_descriptors.size()
            << " words, " << m_nodes.size() << " nodes, k=" << k
            << ", L=" << L << " from " << filename << std::endl;
  return m_descriptors.size() > 0;
}

bool ORBVocabulary::loadFromBinaryFile(const std::string &filename)
{
  std::ifstream f(filename, std::ios::binary);
  if (!f.is_open())
  {
    std::cerr << "[ORBVocabulary] Failed to open binary file: " << filename << std::endl;
    return false;
  }

  m_descriptors.clear();
  m_idf.clear();
  m_nodes.clear();

  // Read number of descriptors
  uint32_t num_words = 0;
  f.read(reinterpret_cast<char *>(&num_words), sizeof(uint32_t));

  if (!f || num_words == 0)
  {
    std::cerr << "[ORBVocabulary] Invalid binary file format or empty vocabulary" << std::endl;
    f.close();
    return false;
  }

  const std::streampos after_header = f.tellg();
  f.seekg(0, std::ios::end);
  const std::streampos file_end = f.tellg();
  const std::streamoff payload_size = file_end - after_header;
  f.seekg(after_header);

  const uint64_t expected_payload_size = static_cast<uint64_t>(num_words) * 32ULL;
  if (payload_size < 0 ||
      expected_payload_size != static_cast<uint64_t>(payload_size) ||
      num_words > 10000000U)
  {
    std::cerr << "[ORBVocabulary] Invalid binary file size for " << filename
              << ": words=" << num_words
              << ", payload=" << static_cast<long long>(payload_size)
              << ", expected=" << expected_payload_size << std::endl;
    f.close();
    return false;
  }

  // Read descriptors (32 bytes each)
  for (uint32_t i = 0; i < num_words; ++i)
  {
    std::vector<uint8_t> bytes(32);
    f.read(reinterpret_cast<char *>(bytes.data()), 32);
    if (!f)
    {
      std::cerr << "[ORBVocabulary] Failed to read descriptor " << i << std::endl;
      m_descriptors.clear();
      m_idf.clear();
      break;
    }
    cv::Mat descriptor(1, 32, CV_8U);
    std::memcpy(descriptor.data, bytes.data(), 32);
    m_descriptors.push_back(descriptor);
  }

  f.close();

  // Compute IDF weights
  m_idf.resize(m_descriptors.size(), 1.0f);
  if (m_descriptors.size() > 0)
  {
    float default_idf = 1.0f / std::log(m_descriptors.size() + 1.0f);
    std::fill(m_idf.begin(), m_idf.end(), default_idf);
  }

  std::cout << "[ORBVocabulary] Loaded " << m_descriptors.size() << " words from " << filename << std::endl;
  return !m_descriptors.empty();
}

int ORBVocabulary::searchWord(const cv::Mat &descriptor) const
{
  if (m_descriptors.empty()) return -1;

  if (m_nodes.size() > 1 && !m_nodes[0].children.empty())
  {
    int node_id = 0;
    while (true)
    {
      const Node &node = m_nodes[node_id];
      if (node.is_leaf) return node.word_id;
      if (node.children.empty()) return -1;

      int best_child = -1;
      int min_dist = INT_MAX;
      for (int child_id : node.children)
      {
        if (child_id < 0 || child_id >= static_cast<int>(m_nodes.size())) continue;
        const Node &child = m_nodes[child_id];
        if (child.descriptor.empty()) continue;
        const int dist = cv::norm(descriptor, child.descriptor, cv::NORM_HAMMING);
        if (dist < min_dist)
        {
          min_dist = dist;
          best_child = child_id;
        }
      }
      if (best_child < 0) return -1;
      node_id = best_child;
    }
  }

  int best_id = -1;
  int min_dist = INT_MAX;

  for (size_t i = 0; i < m_descriptors.size(); ++i)
  {
    int dist = cv::norm(descriptor, m_descriptors[i], cv::NORM_HAMMING);
    if (dist < min_dist)
    {
      min_dist = dist;
      best_id = i;
    }
  }

  return best_id;
}

void ORBVocabulary::transform(const cv::Mat &descriptors, BowVector &bow, FeatureVector &fv)
{
  bow.clear();
  fv.clear();

  if (descriptors.empty() || m_descriptors.empty()) return;

  // Map: word_id -> weight (for BoW)
  std::map<size_t, float> bow_vec;
  // Map: word_id -> list of descriptor indices (for FeatureVector)
  std::map<size_t, std::vector<unsigned int>> fv_vec;

  // For each input descriptor, find nearest vocabulary word
  for (int i = 0; i < descriptors.rows; ++i)
  {
    cv::Mat descriptor = descriptors.row(i);
    int word_id = searchWord(descriptor);

    if (word_id >= 0)
    {
      bow_vec[word_id] += 1.0f;
      fv_vec[word_id].push_back(i);
    }
  }

  // Normalize BoW: TF-IDF
  if (!bow_vec.empty())
  {
    float norm = 0.0f;
    for (auto &p : bow_vec)
    {
      // TF: frequency / total descriptors
      float tf = p.second / descriptors.rows;
      // TF-IDF: multiply by IDF weight
      if (p.first < m_idf.size())
      {
        p.second = tf * m_idf[p.first];
      }
      else
      {
        p.second = tf;
      }
      norm += p.second * p.second;
    }
    norm = std::sqrt(norm);
    if (norm > 1e-12f)
    {
      for (auto &p : bow_vec) p.second /= norm;
    }
  }

  // Convert to output format
  bow.assign(bow_vec.begin(), bow_vec.end());
  fv.assign(fv_vec.begin(), fv_vec.end());
}
