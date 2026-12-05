#include "liberty/game/lane_follower.hpp"

#include <algorithm>
#include <cmath>
#include <limits>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>

namespace liberty::game {

namespace {

constexpr float kTwoPi = 6.28318530717958647692f;
constexpr float kMaxLaneHops = 8.0f;

glm::vec2 left_of(const glm::vec2& direction) {
  return glm::vec2(-direction.y, direction.x);
}

glm::vec2 direction_of(const Lane& lane) {
  const glm::vec2 delta = lane.end - lane.start;
  const float length = glm::length(delta);
  if (length < 1.0e-5f) {
    return glm::vec2(0.0f, 1.0f);
  }
  return delta / length;
}

/// Angulo en (-pi, pi].
float wrap_angle(float angle) {
  float wrapped = std::remainder(angle, kTwoPi);
  if (wrapped <= -kTwoPi * 0.5f) {
    wrapped += kTwoPi;
  }
  return wrapped;
}

float heading_of(const Lane& lane) {
  const glm::vec2 direction = direction_of(lane);
  return std::atan2(direction.x, direction.y);
}

}  // namespace

LaneFollower::LaneFollower(const RoadNetwork& network, LaneId start_lane,
                           float progress, const LaneFollowerConfig& config)
    : network_(&network), config_(config), lane_(start_lane) {
  const Lane& start = network.lane(start_lane);
  progress_ = std::clamp(progress, 0.0f, start.length);
}

VehicleInput LaneFollower::update(const glm::vec3& position,
                                  const glm::vec3& velocity, float yaw,
                                  float dt) {
  const glm::vec2 pos(position.x, position.z);
  const float speed = glm::length(glm::vec2(velocity.x, velocity.z));

  advance_to_containing_lane(pos);

  const Lane& current = network_->lane(lane_);
  const glm::vec2 direction = direction_of(current);
  const glm::vec2 relative = pos - current.start;
  progress_ = std::clamp(glm::dot(relative, direction), 0.0f, current.length);
  lateral_error_ = glm::dot(relative, left_of(direction));

  const float lookahead =
      std::clamp(config_.lookahead_min + speed * config_.lookahead_per_speed,
                 config_.lookahead_min, config_.lookahead_max);
  const glm::vec2 target = aim_point(progress_ + lookahead);
  const glm::vec2 to_target = target - pos;
  const float desired_yaw = std::atan2(to_target.x, to_target.y);
  heading_error_ = wrap_angle(desired_yaw - yaw);

  const float steer_command =
      std::clamp(config_.steer_gain * heading_error_, -1.0f, 1.0f);
  const float max_delta = config_.steer_rate * std::max(dt, 0.0f);
  steer_ += std::clamp(steer_command - steer_, -max_delta, max_delta);

  const float limit = std::min(current.speed_limit, speed_limit_override_);
  const float remaining = std::max(current.length - progress_, 0.0f);
  float effective_limit = limit;

  // Giro a la vista: hay que llegar al nodo a velocidad de giro.
  const float turn_speed = upcoming_turn_speed();
  if (turn_speed < effective_limit) {
    const float brake_distance =
        (speed * speed - turn_speed * turn_speed) / (2.0f * config_.turn_decel);
    if (remaining <= brake_distance + config_.dead_end_margin) {
      effective_limit = turn_speed;
    }
  }
  // Carril sin salida: parar al final.
  if (current.next.empty()) {
    const float brake_distance =
        speed * speed / (2.0f * config_.turn_decel);
    if (remaining <= brake_distance + config_.dead_end_margin) {
      effective_limit = 0.0f;
    }
  }

  target_speed_ = effective_limit;
  const float speed_error = target_speed_ - speed;

  VehicleInput input;
  input.steer = steer_;
  if (speed_error >= 0.0f) {
    input.throttle = std::clamp(speed_error * config_.speed_gain, 0.0f, 1.0f);
  } else {
    const float excess = -speed_error - config_.overspeed_margin;
    input.brake = std::clamp(excess * config_.brake_gain, 0.0f, 1.0f);
  }
  return input;
}

LaneId LaneFollower::lane() const { return lane_; }

float LaneFollower::progress() const { return progress_; }

float LaneFollower::lateral_error() const { return lateral_error_; }

float LaneFollower::heading_error() const { return heading_error_; }

float LaneFollower::target_speed() const { return target_speed_; }

void LaneFollower::set_speed_limit_override(float limit) {
  speed_limit_override_ = limit;
}

glm::vec2 LaneFollower::aim_point(float s) const {
  LaneId id = lane_;
  float remaining = std::max(s, 0.0f);
  for (int hop = 0; hop < kMaxLaneHops; ++hop) {
    const Lane& target = network_->lane(id);
    if (remaining <= target.length || target.next.empty()) {
      return network_->point_at(id, std::min(remaining, target.length));
    }
    remaining -= target.length;
    id = target.next.front();
  }
  const Lane& last = network_->lane(id);
  return last.end;
}

float LaneFollower::upcoming_turn_speed() const {
  const Lane& current = network_->lane(lane_);
  if (current.next.empty()) {
    return std::numeric_limits<float>::max();
  }
  const Lane& next = network_->lane(current.next.front());
  const float turn = std::abs(
      wrap_angle(heading_of(next) - heading_of(current)));
  if (turn < config_.turn_angle_threshold) {
    return std::numeric_limits<float>::max();
  }
  return config_.turn_speed;
}

void LaneFollower::advance_to_containing_lane(const glm::vec2& position) {  for (int hop = 0; hop < kMaxLaneHops; ++hop) {
    const Lane& current = network_->lane(lane_);
    const glm::vec2 direction = direction_of(current);
    const float s = glm::dot(position - current.start, direction);
    if (s >= current.length && !current.next.empty()) {
      lane_ = current.next.front();
      progress_ = 0.0f;
      continue;
    }
    break;
  }
}

}  // namespace liberty::game
