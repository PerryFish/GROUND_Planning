#ifndef ROS2_PARAM_HELPER_H_
#define ROS2_PARAM_HELPER_H_

#include <rclcpp/rclcpp.hpp>

#include <algorithm>
#include <string>
#include <type_traits>
#include <vector>

namespace ros2_param
{

template <typename T>
struct is_double_vector : std::false_type {};

template <>
struct is_double_vector<std::vector<double>> : std::true_type {};

inline std::string normalizeName(std::string name)
{
  std::replace(name.begin(), name.end(), '/', '.');
  while (!name.empty() && name.front() == '.')
  {
    name.erase(name.begin());
  }
  return name;
}

template <typename T, typename DefaultT>
void param(const rclcpp::Node::SharedPtr &node, const std::string &name, T &value, const DefaultT &default_value)
{
  // ROS2 migration note: this keeps the old nh.param call sites ordered exactly
  // as before while using declare_parameter/get_parameter underneath.
  const std::string ros2_name = normalizeName(name);
  const T typed_default(default_value);
  if (!node->has_parameter(ros2_name))
  {
    try
    {
      node->declare_parameter<T>(ros2_name, typed_default);
    }
    catch (const rclcpp::exceptions::InvalidParameterTypeException &)
    {
      if constexpr (std::is_same<T, double>::value)
      {
        node->declare_parameter<int64_t>(ros2_name, static_cast<int64_t>(typed_default));
      }
      else if constexpr (is_double_vector<T>::value)
      {
        node->declare_parameter<std::vector<int64_t>>(ros2_name, std::vector<int64_t>{});
      }
      else
      {
        throw;
      }
    }
  }
  if (!node->get_parameter(ros2_name, value))
  {
    if constexpr (std::is_same<T, double>::value)
    {
      int64_t int_value = 0;
      if (node->get_parameter(ros2_name, int_value))
      {
        value = static_cast<double>(int_value);
        return;
      }
    }
    else if constexpr (is_double_vector<T>::value)
    {
      std::vector<int64_t> int_values;
      if (node->get_parameter(ros2_name, int_values))
      {
        value.clear();
        value.reserve(int_values.size());
        for (const auto int_value : int_values)
        {
          value.push_back(static_cast<double>(int_value));
        }
        return;
      }
    }
    value = typed_default;
  }
}

template <typename T>
bool get(const rclcpp::Node::SharedPtr &node, const std::string &name, T &value)
{
  const std::string ros2_name = normalizeName(name);
  if (node->get_parameter(ros2_name, value))
  {
    return true;
  }
  if constexpr (std::is_same<T, double>::value)
  {
    int64_t int_value = 0;
    if (node->get_parameter(ros2_name, int_value))
    {
      value = static_cast<double>(int_value);
      return true;
    }
  }
  else if constexpr (is_double_vector<T>::value)
  {
    std::vector<int64_t> int_values;
    if (node->get_parameter(ros2_name, int_values))
    {
      value.clear();
      value.reserve(int_values.size());
      for (const auto int_value : int_values)
      {
        value.push_back(static_cast<double>(int_value));
      }
      return true;
    }
  }
  return false;
}

} // namespace ros2_param

#endif // ROS2_PARAM_HELPER_H_
