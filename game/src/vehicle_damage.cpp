#include "liberty/game/vehicle_damage.hpp"

#include <algorithm>

namespace liberty::game {

namespace {

float clamp01(float value) {
  return std::max(0.0f, std::min(value, 1.0f));
}

}  // namespace

void VehicleDamage::add_impact(DamageZone zone, float closing_speed) {
  if (zone == DamageZone::count || !(closing_speed > kImpactThreshold)) {
    return;
  }
  const float severity = clamp01(
      (closing_speed - kImpactThreshold) /
      (kFullImpactSpeed - kImpactThreshold));
  const std::size_t index = static_cast<std::size_t>(zone);
  zones_[index] =
      std::min(1.0f, zones_[index] + severity * kDamagePerFullImpact);
}

void VehicleDamage::clear() { zones_.fill(0.0f); }

float VehicleDamage::zone(DamageZone zone) const {
  if (zone == DamageZone::count) {
    return 0.0f;
  }
  return zones_[static_cast<std::size_t>(zone)];
}

float VehicleDamage::total() const {
  float sum = 0.0f;
  for (const float value : zones_) {
    sum += value;
  }
  return sum / static_cast<float>(kZoneCount);
}

float VehicleDamage::torque_scale() const {
  return 1.0f - 0.75f * zone(DamageZone::engine);
}

float VehicleDamage::steer_scale() const {
  return 1.0f - 0.60f * zone(DamageZone::front);
}

float VehicleDamage::steer_pull() const {
  return (zone(DamageZone::right) - zone(DamageZone::left)) * kMaxSteerPull;
}

float VehicleDamage::wheel_grip_scale(int wheel_index) const {
  if (wheel_index < 0 || wheel_index >= 4) {
    return 1.0f;
  }
  const bool front = wheel_index < 2;
  const bool left = (wheel_index % 2) == 0;

  float scale = 1.0f;
  scale *= 1.0f - 0.35f * zone(front ? DamageZone::front : DamageZone::rear);
  scale *=
      1.0f - 0.40f * zone(left ? DamageZone::left : DamageZone::right);
  return std::max(scale, kMinGripScale);
}

}  // namespace liberty::game
