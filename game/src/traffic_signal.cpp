#include "liberty/game/traffic_signal.hpp"

#include <algorithm>
#include <utility>

namespace liberty::game {

TrafficSignal::TrafficSignal(std::vector<std::vector<LaneId>> phases,
                             const TrafficSignalConfig& config)
    : phases_(std::move(phases)), config_(config) {}

float TrafficSignal::segment() const {
  return config_.green + config_.amber + config_.all_red;
}

int TrafficSignal::phase_of(LaneId lane) const {
  for (std::size_t i = 0; i < phases_.size(); ++i) {
    for (const LaneId id : phases_[i]) {
      if (id == lane) {
        return static_cast<int>(i);
      }
    }
  }
  return -1;
}

bool TrafficSignal::controls(LaneId lane) const { return phase_of(lane) >= 0; }

std::size_t TrafficSignal::phase_count() const { return phases_.size(); }

const TrafficSignalConfig& TrafficSignal::config() const { return config_; }

int TrafficSignal::phase() const { return phase_; }

void TrafficSignal::update(float dt) {
  phase_elapsed_ += dt;

  if (priority_active_) {
    // Verde forzado: el ciclo no avanza y se queda al inicio del verde de la
    // fase prioritaria.
    priority_remaining_ -= dt;
    phase_ = priority_phase_;
    phase_elapsed_ = 0.0f;
    if (priority_remaining_ <= 0.0f) {
      priority_active_ = false;
      priority_remaining_ = 0.0f;
    }
    return;
  }

  const float total = segment();
  while (total > 0.0f && phase_elapsed_ >= total) {
    phase_elapsed_ -= total;
    if (!phases_.empty()) {
      phase_ = (phase_ + 1) % static_cast<int>(phases_.size());
    }
  }
}

SignalState TrafficSignal::state(LaneId lane) const {
  const int index = phase_of(lane);
  if (index < 0) {
    return SignalState::Green;
  }
  if (index != phase_) {
    return SignalState::Red;
  }
  if (phase_elapsed_ < config_.green) {
    return SignalState::Green;
  }
  if (phase_elapsed_ < config_.green + config_.amber) {
    return SignalState::Amber;
  }
  return SignalState::Red;
}

float TrafficSignal::time_to_green(LaneId lane) const {
  const int target = phase_of(lane);
  if (target < 0 || phases_.empty()) {
    return 0.0f;
  }
  if (priority_active_) {
    return priority_phase_ == target ? 0.0f : priority_remaining_;
  }

  const float total = segment();
  const int count = static_cast<int>(phases_.size());
  int current = phase_;
  float elapsed = phase_elapsed_;
  float waited = 0.0f;
  for (int i = 0; i < count; ++i) {
    if (current == target && elapsed < config_.green) {
      return waited;
    }
    waited += total - elapsed;
    elapsed = 0.0f;
    current = (current + 1) % count;
  }
  return waited;
}

void TrafficSignal::request_priority(LaneId lane) {
  const int index = phase_of(lane);
  if (index < 0) {
    return;
  }
  priority_phase_ = index;
  priority_active_ = true;
  priority_remaining_ =
      std::min(priority_remaining_ + config_.priority_hold, config_.priority_max);
  phase_ = index;
  phase_elapsed_ = 0.0f;
}

bool TrafficSignal::priority_active() const { return priority_active_; }

float TrafficSignal::priority_remaining() const { return priority_remaining_; }

}  // namespace liberty::game
