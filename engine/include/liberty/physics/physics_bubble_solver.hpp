#pragma once

#include <cstddef>
#include <cstdint>
#include <span>

namespace liberty::physics {

enum class BubbleTier : std::uint8_t {
  Near = 0,
  Mid = 1,
  Far = 2,
  Sleep = 3
};

struct BubbleVec3 {
  float x = 0.0f;
  float y = 0.0f;
  float z = 0.0f;
};

struct BubbleConfig {
  float near_radius_sq = 1225.0f;   // 35.0 m
  float mid_radius_sq = 6400.0f;    // 80.0 m
  float far_radius_sq = 25600.0f;   // 160.0 m
  bool planar_xz = true;
};

struct BubbleStats {
  std::uint32_t near_count = 0;
  std::uint32_t mid_count = 0;
  std::uint32_t far_count = 0;
  std::uint32_t sleep_count = 0;
  std::uint32_t active_ticks = 0;
};

class PhysicsBubbleSolver {
 public:
  static constexpr std::uint32_t kBucketCount = 8u;
  static constexpr std::uint32_t kBucketMask = 7u;

  [[nodiscard]] static BubbleTier classify_distance_sq(
      float dist_sq, const BubbleConfig& cfg) noexcept;

  [[nodiscard]] static std::uint8_t compute_bucket(
      std::int32_t entity_id, std::uint32_t tick) noexcept;

  [[nodiscard]] static bool should_tick_tier(
      BubbleTier tier, std::int32_t entity_id, std::uint32_t tick) noexcept;

  static BubbleStats evaluate_batch(
      BubbleVec3 origin,
      std::span<const BubbleVec3> positions,
      std::span<const std::int32_t> entity_ids,
      std::uint32_t tick,
      const BubbleConfig& cfg,
      std::span<std::uint8_t> out_tiers,
      std::span<std::uint8_t> out_tick_flags) noexcept;
};

}  // namespace liberty::physics
