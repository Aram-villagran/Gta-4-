#include "liberty/physics/physics_bubble_solver.hpp"

#include <array>
#include <cassert>
#include <cstdint>
#include <iostream>

using liberty::physics::BubbleConfig;
using liberty::physics::BubbleStats;
using liberty::physics::BubbleTier;
using liberty::physics::BubbleVec3;
using liberty::physics::PhysicsBubbleSolver;

namespace {

void test_tier_classification() {
  BubbleConfig cfg{};
  cfg.near_radius_sq = 100.0f;
  cfg.mid_radius_sq = 400.0f;
  cfg.far_radius_sq = 900.0f;

  assert(PhysicsBubbleSolver::classify_distance_sq(0.0f, cfg) == BubbleTier::Near);
  assert(PhysicsBubbleSolver::classify_distance_sq(100.0f, cfg) == BubbleTier::Near);
  assert(PhysicsBubbleSolver::classify_distance_sq(250.0f, cfg) == BubbleTier::Mid);
  assert(PhysicsBubbleSolver::classify_distance_sq(900.0f, cfg) == BubbleTier::Far);
  assert(PhysicsBubbleSolver::classify_distance_sq(900.1f, cfg) == BubbleTier::Sleep);
}

void test_eight_buckets_distribution() {
  std::uint32_t far_ticks = 0;
  std::uint32_t mid_ticks = 0;
  for (std::uint32_t tick = 0; tick < 8; ++tick) {
    assert(PhysicsBubbleSolver::should_tick_tier(BubbleTier::Near, 42, tick));
    assert(!PhysicsBubbleSolver::should_tick_tier(BubbleTier::Sleep, 42, tick));
    if (PhysicsBubbleSolver::should_tick_tier(BubbleTier::Mid, 42, tick)) {
      ++mid_ticks;
    }
    if (PhysicsBubbleSolver::should_tick_tier(BubbleTier::Far, 42, tick)) {
      ++far_ticks;
    }
  }
  assert(mid_ticks == 4u);
  assert(far_ticks == 1u);
}

void test_batch_planar_and_3d() {
  BubbleConfig cfg{};
  cfg.near_radius_sq = 100.0f;
  cfg.mid_radius_sq = 400.0f;
  cfg.far_radius_sq = 900.0f;
  cfg.planar_xz = true;

  const BubbleVec3 origin{10.0f, 50.0f, 10.0f};
  const std::array<BubbleVec3, 4> pos{{
      {15.0f, 999.0f, 10.0f},  // dist_sq XZ = 25 -> Near
      {25.0f, 50.0f, 10.0f},   // dist_sq XZ = 225 -> Mid
      {35.0f, 50.0f, 10.0f},   // dist_sq XZ = 625 -> Far
      {50.0f, 50.0f, 10.0f}    // dist_sq XZ = 1600 -> Sleep
  }};
  const std::array<std::int32_t, 4> ids{{0, 0, 0, 0}};
  std::array<std::uint8_t, 4> tiers{};
  std::array<std::uint8_t, 4> flags{};

  const BubbleStats st = PhysicsBubbleSolver::evaluate_batch(
      origin, pos, ids, 0u, cfg, tiers, flags);

  assert(st.near_count == 1u && st.mid_count == 1u);
  assert(st.far_count == 1u && st.sleep_count == 1u);
  assert(st.active_ticks == 3u);
  assert(flags[0] == 1u && flags[1] == 1u && flags[2] == 1u && flags[3] == 0u);
}

}  // namespace

int main() {
  test_tier_classification();
  test_eight_buckets_distribution();
  test_batch_planar_and_3d();
  std::cout << "test_physics_bubble: OK\n";
  return 0;
}
