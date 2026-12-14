#include "liberty/physics/physics_bubble_solver.hpp"

#include <algorithm>

namespace liberty::physics {

BubbleTier PhysicsBubbleSolver::classify_distance_sq(
    float dist_sq, const BubbleConfig& cfg) noexcept {
  if (dist_sq <= cfg.near_radius_sq) {
    return BubbleTier::Near;
  }
  if (dist_sq <= cfg.mid_radius_sq) {
    return BubbleTier::Mid;
  }
  if (dist_sq <= cfg.far_radius_sq) {
    return BubbleTier::Far;
  }
  return BubbleTier::Sleep;
}

std::uint8_t PhysicsBubbleSolver::compute_bucket(
    std::int32_t entity_id, std::uint32_t tick) noexcept {
  const std::uint32_t uid = static_cast<std::uint32_t>(entity_id);
  return static_cast<std::uint8_t>((uid + tick) & kBucketMask);
}

bool PhysicsBubbleSolver::should_tick_tier(
    BubbleTier tier, std::int32_t entity_id, std::uint32_t tick) noexcept {
  if (tier == BubbleTier::Near) {
    return true;
  }
  if (tier == BubbleTier::Sleep) {
    return false;
  }
  const std::uint8_t bucket = compute_bucket(entity_id, tick);
  if (tier == BubbleTier::Mid) {
    return (bucket & 1u) == 0u;
  }
  return bucket == 0u;
}

BubbleStats PhysicsBubbleSolver::evaluate_batch(
    BubbleVec3 origin,
    std::span<const BubbleVec3> positions,
    std::span<const std::int32_t> entity_ids,
    std::uint32_t tick,
    const BubbleConfig& cfg,
    std::span<std::uint8_t> out_tiers,
    std::span<std::uint8_t> out_tick_flags) noexcept {
  BubbleStats stats{};
  const std::size_t count = std::min({
      positions.size(),
      entity_ids.size(),
      out_tiers.size(),
      out_tick_flags.size()});

  for (std::size_t i = 0; i < count; ++i) {
    const float dx = positions[i].x - origin.x;
    const float dy = cfg.planar_xz ? 0.0f : (positions[i].y - origin.y);
    const float dz = positions[i].z - origin.z;
    const float dist_sq = dx * dx + dy * dy + dz * dz;

    const BubbleTier tier = classify_distance_sq(dist_sq, cfg);
    const bool active = should_tick_tier(tier, entity_ids[i], tick);

    out_tiers[i] = static_cast<std::uint8_t>(tier);
    out_tick_flags[i] = active ? 1u : 0u;

    switch (tier) {
      case BubbleTier::Near:
        ++stats.near_count;
        break;
      case BubbleTier::Mid:
        ++stats.mid_count;
        break;
      case BubbleTier::Far:
        ++stats.far_count;
        break;
      case BubbleTier::Sleep:
        ++stats.sleep_count;
        break;
    }
    stats.active_ticks += active ? 1u : 0u;
  }
  return stats;
}

}  // namespace liberty::physics
