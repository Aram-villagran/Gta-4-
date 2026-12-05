#include <catch2/catch_test_macros.hpp>

#include <cmath>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>

#include "liberty/game/road_network.hpp"

namespace {

using liberty::game::LaneId;
using liberty::game::RoadNetwork;

constexpr float kEpsilon = 1.0e-4f;
constexpr float kPi = 3.14159265358979323846f;

}  // namespace

TEST_CASE("red: carril recto con longitud y puntos acotados", "[road]") {
  RoadNetwork network;
  const auto a = network.add_node(glm::vec2(0.0f, 0.0f));
  const auto b = network.add_node(glm::vec2(0.0f, 40.0f));
  const LaneId lane = network.add_lane(a, b);

  REQUIRE(network.node_count() == 2);
  REQUIRE(network.lane_count() == 1);
  REQUIRE(std::abs(network.lane(lane).length - 40.0f) < kEpsilon);

  const glm::vec2 middle = network.point_at(lane, 20.0f);
  REQUIRE(std::abs(middle.x) < kEpsilon);
  REQUIRE(std::abs(middle.y - 20.0f) < kEpsilon);

  const glm::vec2 before = network.point_at(lane, -5.0f);
  REQUIRE(std::abs(before.y) < kEpsilon);
  const glm::vec2 after = network.point_at(lane, 100.0f);
  REQUIRE(std::abs(after.y - 40.0f) < kEpsilon);

  const glm::vec2 edge = network.point_at_offset(lane, 0.0f, 2.0f);
  REQUIRE(std::abs(edge.x + 2.0f) < kEpsilon);  // izquierda de +Z es -X
}

TEST_CASE("red: el desplazamiento negativo queda a la derecha", "[road]") {
  RoadNetwork network;
  const auto a = network.add_node(glm::vec2(0.0f, 0.0f));
  const auto b = network.add_node(glm::vec2(30.0f, 0.0f));
  const LaneId lane = network.add_lane(a, b, -1.75f);

  const glm::vec2 right = network.point_at(lane, 10.0f);
  REQUIRE(std::abs(right.x - 10.0f) < kEpsilon);
  REQUIRE(std::abs(right.y + 1.75f) < kEpsilon);
  REQUIRE(std::abs(network.heading_at(lane) - kPi * 0.5f) < kEpsilon);
}

TEST_CASE("red: solo se conectan carriles contiguos", "[road]") {
  RoadNetwork network;
  const auto a = network.add_node(glm::vec2(0.0f, 0.0f));
  const auto b = network.add_node(glm::vec2(0.0f, 20.0f));
  const auto c = network.add_node(glm::vec2(20.0f, 20.0f));
  const LaneId forward = network.add_lane(a, b);
  const LaneId backwards = network.add_lane(c, b);
  const LaneId exit_lane = network.add_lane(b, c);

  REQUIRE_FALSE(network.connect(forward, forward));
  REQUIRE_FALSE(network.connect(forward, backwards));
  REQUIRE(network.lane(forward).next.empty());

  REQUIRE(network.connect(forward, exit_lane));
  REQUIRE(network.lane(forward).next.size() == 1);
  REQUIRE(network.next_lanes(forward).front() == exit_lane);
}

TEST_CASE("red: la manzana en cruz tiene cuatro accesos", "[road]") {
  const RoadNetwork network = RoadNetwork::make_cross(40.0f);
  REQUIRE(network.node_count() == 5);
  REQUIRE(network.lane_count() == 8);

  int incoming_with_exit = 0;
  int outgoing_without_entry = 0;
  for (LaneId lane = 0; lane < network.lane_count(); ++lane) {
    if (network.lane(lane).next.empty()) {
      ++outgoing_without_entry;
    } else {
      REQUIRE(network.lane(lane).next.size() == 1);
      ++incoming_with_exit;
    }
  }
  REQUIRE(incoming_with_exit == 4);
  REQUIRE(outgoing_without_entry == 4);

  // Rumbos coherentes y longitud de cada brazo.
  for (LaneId lane = 0; lane < network.lane_count(); ++lane) {
    const glm::vec2 direction =
        network.lane(lane).end - network.lane(lane).start;
    REQUIRE(std::abs(glm::length(direction) - 40.0f) < kEpsilon);
    const float heading = network.heading_at(lane);
    const glm::vec2 forward(std::sin(heading), std::cos(heading));
    REQUIRE(glm::length(forward - direction / 40.0f) < 1.0e-3f);
  }

  // Los dos sentidos del brazo norte van separados 3,5 m y por la derecha.
  const auto& north_in = network.lane(0);
  const auto& north_out = network.lane(1);
  REQUIRE(std::abs(std::abs(north_in.start.x - north_out.start.x) - 3.5f) <
          kEpsilon);
}
