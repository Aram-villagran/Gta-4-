#include <catch2/catch_test_macros.hpp>

#include <cstdint>
#include <vector>

#include "liberty/core/job_system.hpp"

namespace {

constexpr std::size_t kParticles = 2048;
constexpr std::uint32_t kMultiplier = 1664525u;
constexpr std::uint32_t kIncrement = 1013904223u;

std::vector<std::uint32_t> initial_state() {
  std::vector<std::uint32_t> state(kParticles);
  std::uint32_t seed = 0xC0FFEEu;
  for (auto& value : state) {
    value = seed;
    seed = seed * kMultiplier + kIncrement;
  }
  return state;
}

std::uint64_t run(bool parallel, int steps) {
  std::vector<std::uint32_t> state = initial_state();
  liberty::core::JobSystem jobs(3);

  for (int step = 0; step < steps; ++step) {
    if (parallel) {
      jobs.parallel_for(
          kParticles, 128,
          [&state](std::size_t begin, std::size_t end) {
            for (std::size_t i = begin; i < end; ++i) {
              state[i] = state[i] * kMultiplier + kIncrement;
            }
          });
    } else {
      for (auto& value : state) {
        value = value * kMultiplier + kIncrement;
      }
    }
  }

  std::uint64_t hash = 1469598103934665603ull;
  const auto* bytes =
      reinterpret_cast<const unsigned char*>(state.data());
  for (std::size_t i = 0; i < state.size() * sizeof(std::uint32_t); ++i) {
    hash ^= bytes[i];
    hash *= 1099511628211ull;
  }
  return hash;
}

}  // namespace

TEST_CASE("determinismo: serial y paralelo producen el mismo estado",
          "[determinism]") {
  const std::uint64_t serial = run(false, 600);
  const std::uint64_t parallel = run(true, 600);
  REQUIRE(serial == parallel);
}

TEST_CASE("determinismo: repeticiones paralelas son identicas",
          "[determinism]") {
  REQUIRE(run(true, 600) == run(true, 600));
}
