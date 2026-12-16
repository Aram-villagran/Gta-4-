#include <catch2/catch_test_macros.hpp>

#include <cstdint>
#include <limits>

#include "liberty/core/arena.hpp"
#include "liberty/core/object_pool.hpp"

using liberty::core::LinearArena;
using liberty::core::ObjectPool;

TEST_CASE("arena: alinea y agota capacidad", "[memory]") {
  LinearArena arena(1024);

  void* aligned_64 = arena.allocate(16, 64);
  REQUIRE(aligned_64 != nullptr);
  REQUIRE(reinterpret_cast<std::uintptr_t>(aligned_64) % 64 == 0);

  void* aligned_32 = arena.allocate(32, 32);
  REQUIRE(aligned_32 != nullptr);
  REQUIRE(reinterpret_cast<std::uintptr_t>(aligned_32) % 32 == 0);

  REQUIRE(arena.used() > 0);
  arena.reset();
  REQUIRE(arena.used() == 0);

  REQUIRE(arena.allocate(2048, 8) == nullptr);
}

TEST_CASE("arena: high water mark se conserva tras reset", "[memory]") {
  LinearArena arena(4096);
  REQUIRE(arena.allocate(100, 8) != nullptr);
  const std::size_t mark = arena.high_water_mark();
  arena.reset();
  REQUIRE(arena.allocate(50, 8) != nullptr);
  REQUIRE(arena.high_water_mark() == mark);
}

TEST_CASE("arena: rechaza alineaciones invalidas y tamano cero",
          "[memory]") {
  LinearArena arena(256);
  REQUIRE(arena.allocate(16, 3) == nullptr);
  REQUIRE(arena.allocate(0, 8) == nullptr);
}

// Regresión: `offset + padding + size` podía desbordar `size_t` y dar por buena
// una reserva imposible; la comparación se hace sin sumar los tres términos.
TEST_CASE("arena: un tamano enorme no desborda la capacidad", "[memory]") {
  LinearArena arena(256);
  REQUIRE(arena.allocate(std::numeric_limits<std::size_t>::max(), 8) ==
          nullptr);
  REQUIRE(arena.used() == 0);
}

namespace {

struct Widget {
  int value;
  explicit Widget(int initial) : value(initial) {}
};

}  // namespace

TEST_CASE("pool: crea, destruye y detecta saturacion", "[memory]") {
  ObjectPool<Widget, 4> pool;

  Widget* first = pool.create(7);
  REQUIRE(first != nullptr);
  REQUIRE(first->value == 7);
  REQUIRE(pool.live() == 1);

  Widget* second = pool.create(9);
  Widget* third = pool.create(11);
  Widget* fourth = pool.create(13);
  REQUIRE(pool.live() == 4);
  REQUIRE(pool.create(15) == nullptr);

  pool.destroy(second);
  REQUIRE(pool.live() == 3);

  Widget* reused = pool.create(17);
  REQUIRE(reused != nullptr);
  REQUIRE(pool.live() == 4);

  pool.destroy(first);
  pool.destroy(third);
  pool.destroy(fourth);
  pool.destroy(reused);
  REQUIRE(pool.live() == 0);
}
