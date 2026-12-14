#include <catch2/catch_test_macros.hpp>

#include <vector>

#include "liberty/core/allocation_counter.hpp"

namespace {
// Sumidero para que el compilador no elimine la reserva: clang puede quitar
// un par new/delete sin uso visible en Release (permitido desde C++14).
int* volatile g_sink = nullptr;
}  // namespace

TEST_CASE("asignaciones: el contador observa nuevas reservas", "[memory]") {
  liberty::core::AllocationProbe probe;
  {
    std::vector<int> values;
    values.resize(4096);
    g_sink = values.data();
  }
  const liberty::core::AllocationCounters delta = probe.delta();
  REQUIRE(delta.allocations >= 1);
  REQUIRE(delta.deallocations >= 1);
}
