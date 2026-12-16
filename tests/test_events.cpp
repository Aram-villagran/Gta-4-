#include <catch2/catch_test_macros.hpp>

#include <vector>
#include <memory>
#include <string>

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

// Regresión: un evento pequeño pero no trivial (std::string, shared_ptr) no
// puede viajar por memcpy en el almacenamiento inline.
TEST_CASE("eventos: tipos no triviales se copian y destruyen bien", "[events]") {
  struct Owned {
    std::string text;
    std::shared_ptr<int> token;
  };
  static_assert(sizeof(Owned) <= 64, "debe caber en el almacenamiento inline");

  liberty::core::EventBus bus;
  std::string received;
  bus.subscribe<Owned>(
      [&received](const Owned& event) { received = event.text; });

  auto token = std::make_shared<int>(7);
  {
    // Texto más largo que el SSO para forzar memoria dinámica.
    Owned temporary{std::string(40, 'x'), token};
    bus.publish(temporary);
  }  // el original se destruye antes de dispatch()
  REQUIRE(token.use_count() == 2);
  bus.dispatch();
  REQUIRE(received == std::string(40, 'x'));
  REQUIRE(token.use_count() == 1);

  bus.publish(Owned{std::string(40, 'y'), token});
  REQUIRE(token.use_count() == 2);
  bus.clear();
  REQUIRE(token.use_count() == 1);
}

// Regresión: publicar desde un handler añadía al vector que se estaba
// recorriendo y `clear()` borraba el evento recién encolado. Ahora se reparte
// una cola local y lo publicado se entrega en el siguiente dispatch.
TEST_CASE("eventos: publicar desde un handler se entrega despues", "[events]") {
  liberty::core::EventBus bus;
  std::vector<int> received;
  bus.subscribe<Ping>([&bus, &received](const Ping& event) {
    received.push_back(event.value);
    if (event.value < 3) {
      bus.publish(Ping{event.value + 1});
    }
  });

  bus.publish(Ping{1});
  bus.dispatch();
  REQUIRE(received == std::vector<int>{1});
  REQUIRE(bus.pending() == 1);

  bus.dispatch();
  REQUIRE(received == std::vector<int>{1, 2});
  bus.dispatch();
  REQUIRE(received == std::vector<int>{1, 2, 3});
  REQUIRE(bus.pending() == 0);
}

// Los eventos con heap publicados durante el reparto también sobreviven: no se
// destruyen al vaciar la cola que se estaba entregando.
TEST_CASE("eventos: un handler puede publicar un evento con heap", "[events]") {
  struct Owned {
    std::string text;
    std::shared_ptr<int> token;
  };
  liberty::core::EventBus bus;
  auto token = std::make_shared<int>(7);
  std::vector<std::string> received;
  bus.subscribe<Owned>([&bus, &received, &token](const Owned& event) {
    received.push_back(event.text);
    if (received.size() == 1) {
      bus.publish(Owned{std::string(40, 'z'), token});
    }
  });

  bus.publish(Owned{std::string(40, 'y'), token});
  bus.dispatch();
  REQUIRE(received == std::vector<std::string>{std::string(40, 'y')});
  REQUIRE(token.use_count() == 2);
  bus.dispatch();
  REQUIRE(received ==
          std::vector<std::string>{std::string(40, 'y'), std::string(40, 'z')});
  REQUIRE(token.use_count() == 1);
}
