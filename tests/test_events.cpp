#include <catch2/catch_test_macros.hpp>

#include <vector>

#include "liberty/core/event_bus.hpp"

namespace {

struct Ping {
  int value = 0;
};

struct LargeEvent {
  int value = 0;
  unsigned char payload[256] = {};
};

}  // namespace

TEST_CASE("eventos: entrega FIFO y vacia la cola", "[events]") {
  liberty::core::EventBus bus;
  std::vector<int> received;
  bus.subscribe<Ping>(
      [&received](const Ping& event) { received.push_back(event.value); });

  bus.publish(Ping{1});
  bus.publish(Ping{2});
  bus.publish(Ping{3});
  REQUIRE(bus.pending() == 3);

  bus.dispatch();
  REQUIRE(received == std::vector<int>{1, 2, 3});
  REQUIRE(bus.pending() == 0);
}

TEST_CASE("eventos: orden de suscripcion", "[events]") {
  liberty::core::EventBus bus;
  std::vector<int> order;
  bus.subscribe<Ping>([&order](const Ping&) { order.push_back(1); });
  bus.subscribe<Ping>([&order](const Ping&) { order.push_back(2); });

  bus.publish(Ping{});
  bus.dispatch();

  REQUIRE(order == std::vector<int>{1, 2});
}

TEST_CASE("eventos: tipos distintos no se mezclan", "[events]") {
  liberty::core::EventBus bus;
  int pings = 0;
  int larges = 0;
  bus.subscribe<Ping>([&pings](const Ping&) { ++pings; });
  bus.subscribe<LargeEvent>([&larges](const LargeEvent&) { ++larges; });

  bus.publish(Ping{});
  LargeEvent large;
  large.value = 42;
  bus.publish(large);

  bus.dispatch();
  REQUIRE(pings == 1);
  REQUIRE(larges == 1);
}

TEST_CASE("eventos: clear descarta sin entregar", "[events]") {
  liberty::core::EventBus bus;
  int count = 0;
  bus.subscribe<Ping>([&count](const Ping&) { ++count; });

  bus.publish(Ping{});
  bus.clear();
  REQUIRE(bus.pending() == 0);

  bus.dispatch();
  REQUIRE(count == 0);
}
