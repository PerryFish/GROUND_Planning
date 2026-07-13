#ifndef VIKIT_PERFORMANCE_MONITOR_H_
#define VIKIT_PERFORMANCE_MONITOR_H_

namespace vk {

class PerformanceMonitor
{
public:
  explicit PerformanceMonitor(const char *) {}
  void start() {}
  void stop() {}
};

}  // namespace vk

#endif  // VIKIT_PERFORMANCE_MONITOR_H_
