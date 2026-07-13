#ifndef VIKIT_ROBUST_COST_H_
#define VIKIT_ROBUST_COST_H_

#include <cmath>

namespace vk {

class AbstractRobustCost
{
public:
  virtual ~AbstractRobustCost() = default;
  virtual double weight(double e) const { return 1.0 / std::max(1.0, std::abs(e)); }
};

class HuberWeightFunction : public AbstractRobustCost
{
public:
  explicit HuberWeightFunction(double k = 1.345) : k_(k) {}
  double weight(double e) const override
  {
    const double a = std::abs(e);
    return a <= k_ ? 1.0 : k_ / a;
  }
private:
  double k_;
};

}  // namespace vk

#endif  // VIKIT_ROBUST_COST_H_
