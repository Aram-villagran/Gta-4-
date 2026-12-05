#include "liberty/game/idm.hpp"

#include <algorithm>
#include <cmath>
#include <limits>

namespace liberty::game {

IdmModel::IdmModel(const IdmConfig& config) : config_(config) {}

float IdmModel::acceleration(float speed, float gap,
                             float leader_speed) const {
  const float v = std::max(speed, 0.0f);
  const float ratio = v / std::max(config_.desired_speed, 0.1f);
  const float free_road =
      config_.max_acceleration *
      (1.0f - std::pow(ratio, config_.delta));

  if (!std::isfinite(gap)) {
    return free_road;
  }
  if (gap < 0.1f) {
    return -config_.max_deceleration;
  }

  const float closing = v - leader_speed;
  const float interaction = v * config_.time_headway +
                            v * closing /
                                (2.0f * std::sqrt(config_.max_acceleration *
                                                  config_.comfortable_deceleration));
  const float desired_gap = config_.minimum_gap + std::max(interaction, 0.0f);
  const float radicand = desired_gap / std::max(gap, 0.1f);
  const float following =
      config_.max_acceleration * radicand * radicand;

  return std::clamp(free_road - following, -config_.max_deceleration,
                    config_.max_acceleration);
}

const IdmConfig& IdmModel::config() const { return config_; }

void IdmModel::set_desired_speed(float desired_speed) {
  config_.desired_speed = desired_speed;
}

}  // namespace liberty::game
