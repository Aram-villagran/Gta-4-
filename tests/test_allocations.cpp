#include <catch2/catch_test_macros.hpp>

#include <vector>

#include "liberty/core/allocation_counter.hpp"

TEST_CASE("asignaciones: el contador observa nuevas reservas", "[memory]") {
  liberty::core::AllocationProbe probe;
  {
    std::vector<int> values;
    values.resize(4096);
  }
  const liberty::core::AllocationCounters delta = probe.delta();
  REQUIRE(delta.allocations >= 1);
  REQUIRE(delta.deallocations >= 1);
}
