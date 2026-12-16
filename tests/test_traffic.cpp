#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <vector>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/idm.hpp"
#include "liberty/game/road_network.hpp"
#include "liberty/game/traffic_fleet.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

using liberty::game::IdmModel;
using liberty::game::LaneId;
using liberty::game::RoadNetwork;
using liberty::game::TrafficCarSpawn;
using liberty::game::TrafficFleet;
using liberty::game::VehicleConfig;
using liberty::physics::PhysicsWorld;

constexpr float kStep = 1.0f / 60.0f;
constexpr float kInfinity = std::numeric_limits<float>::infinity();

void add_ground(PhysicsWorld& world) {
  world.add_static_box(glm::vec3(600.0f, 0.5f, 600.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

void add_long_ground(PhysicsWorld& world) {
  world.add_static_box(glm::vec3(600.0f, 0.5f, 6000.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

float center_distance(const TrafficFleet& fleet, std::size_t a,
                      std::size_t b) {
  return glm::length(fleet.car_position(a) - fleet.car_position(b));
}

}  // namespace

TEST_CASE("trafico: idm acelera sin lider y frena cerca de uno", "[traffic]") {
  const IdmModel idm;

  REQUIRE(idm.acceleration(0.0f) > 1.4f);
  REQUIRE(idm.acceleration(5.0f) < idm.acceleration(0.0f));
  REQUIRE(idm.acceleration(10.0f, 4.0f, 2.0f) < -2.0f);
  REQUIRE(idm.acceleration(20.0f, 3.0f, 20.0f) <=
          idm.config().max_acceleration);

  // Equilibrio del seguidor a 10 m/s con separacion libre de 18,7 m.
  REQUIRE(std::abs(idm.acceleration(10.0f, 18.7f, 10.0f)) < 0.1f);
  // Separacion nula: frenada maxima.
  REQUIRE(idm.acceleration(5.0f, 0.0f, 0.0f) <= -7.9f);
}

TEST_CASE("trafico: un seguidor estabiliza la separacion", "[traffic]") {
  PhysicsWorld world;
  add_long_ground(world);
  RoadNetwork network;
  const auto a = network.add_node(glm::vec2(0.0f, 0.0f));
  const auto b = network.add_node(glm::vec2(0.0f, 10000.0f));
  const LaneId lane = network.add_lane(a, b);

  // Dos coches: el de cabeza sin lider y el seguidor 80 m detras.
  std::vector<TrafficCarSpawn> spawns{{lane, 100.0f, 0.0f}, {lane, 20.0f, 0.0f}};
  TrafficFleet fleet(world, network, VehicleConfig{}, spawns);

  float min_center_gap = kInfinity;
  float gap_min = kInfinity;
  float gap_max = 0.0f;
  float gap_sum = 0.0f;
  int samples = 0;
  bool gaps_finite = true;

  // 240 s de rodaje para alcanzar el regimen y 60 s de medida.
  constexpr int kWarmupSteps = 240 * 60;
  constexpr int kTotalSteps = kWarmupSteps + 60 * 60;
  for (int step = 0; step < kTotalSteps; ++step) {
    fleet.update(kStep);
    min_center_gap = std::min(min_center_gap, center_distance(fleet, 0, 1));
    if (step >= kWarmupSteps) {
      const float gap = fleet.gap_ahead(1);
      gaps_finite = gaps_finite && std::isfinite(gap);
      gap_min = std::min(gap_min, gap);
      gap_max = std::max(gap_max, gap);
      gap_sum += gap;
      ++samples;
    }
  }

  REQUIRE(gaps_finite);
  REQUIRE(samples == 60 * 60);
  REQUIRE(min_center_gap > 2.0f);
  const float mean = gap_sum / static_cast<float>(samples);
  REQUIRE(mean > 10.0f);
  REQUIRE((gap_max - gap_min) / mean < 0.2f);
  REQUIRE(fleet.car_speed(0) > 10.0f);
}

TEST_CASE("trafico: veinte coches en el anillo circulan sin colisiones",
          "[traffic]") {
  PhysicsWorld world;
  add_ground(world);
  const RoadNetwork network = RoadNetwork::make_ring(100.0f);

  std::vector<TrafficCarSpawn> spawns;
  for (int side = 0; side < 4; ++side) {
    for (int slot = 0; slot < 5; ++slot) {
      spawns.push_back({static_cast<LaneId>(side),
                        5.0f + 20.0f * static_cast<float>(slot)});
    }
  }
  TrafficFleet fleet(world, network, VehicleConfig{}, spawns);

  float min_center_gap = kInfinity;
  float speed_sum = 0.0f;
  int speed_samples = 0;
  std::size_t changes = 0;
  constexpr int kTotalSteps = 5400;  // 90 s
  for (int step = 0; step < kTotalSteps; ++step) {
    fleet.update(kStep);
    for (std::size_t i = 0; i < fleet.car_count(); ++i) {
      for (std::size_t j = i + 1; j < fleet.car_count(); ++j) {
        min_center_gap = std::min(min_center_gap, center_distance(fleet, i, j));
      }
      if (step >= 600) {
        speed_sum += fleet.car_speed(i);
        ++speed_samples;
      }
      changes += (step == kTotalSteps - 1) ? fleet.lane_changes(i) : 0;
    }
  }

  REQUIRE(min_center_gap > 2.0f);
  REQUIRE(speed_sum / static_cast<float>(speed_samples) > 3.0f);
  REQUIRE(changes >= 40);
}

namespace {

struct FleetSample {
  glm::vec3 position{0.0f};
  float speed = 0.0f;
  float gap = 0.0f;
  float target_speed = 0.0f;
};

/// Cuatro carriles paralelos sin contacto entre sí y sin intersecciones: los
/// coches solo dependen de su propio carril y del que llevan delante. Con dos
/// coches por carril todos caen en FULL, así que ningún coche se salta ticks
/// de IA y el resultado solo puede depender del orden de iteración.
std::vector<FleetSample> run_parallel_fleet(const std::vector<TrafficCarSpawn>& spawns) {
  PhysicsWorld world;
  add_long_ground(world);
  RoadNetwork network;
  for (int i = 0; i < 4; ++i) {
    const auto start = network.add_node(glm::vec2(-30.0f + 20.0f * i, 0.0f));
    const auto end = network.add_node(glm::vec2(-30.0f + 20.0f * i, 100.0f));
    static_cast<void>(network.add_lane(start, end));
  }

  TrafficFleet fleet(world, network, VehicleConfig{}, spawns);
  for (int step = 0; step < 600; ++step) {
    fleet.update(kStep);
  }

  std::vector<FleetSample> samples;
  samples.reserve(fleet.car_count());
  for (std::size_t i = 0; i < fleet.car_count(); ++i) {
    samples.push_back({fleet.car_position(i), fleet.car_speed(i),
                       fleet.gap_ahead(i), fleet.target_speed(i)});
  }
  return samples;
}

}  // namespace

TEST_CASE("trafico: el orden de creacion no altera la simulacion",
          "[traffic][determinism]") {
  // Mismos ocho coches (dos por carril) en orden de creacion directo e inverso.
  std::vector<TrafficCarSpawn> spawns;
  for (LaneId lane = 0; lane < 4; ++lane) {
    spawns.push_back({lane, 95.0f, 0.0f});
    spawns.push_back({lane, 60.0f, 0.0f});
  }
  std::vector<TrafficCarSpawn> reversed(spawns.rbegin(), spawns.rend());

  const std::vector<FleetSample> direct = run_parallel_fleet(spawns);
  const std::vector<FleetSample> inverse = run_parallel_fleet(reversed);
  REQUIRE(direct.size() == inverse.size());

  for (std::size_t i = 0; i < direct.size(); ++i) {
    const FleetSample& a = direct[i];
    const FleetSample& b = inverse[direct.size() - 1 - i];
    REQUIRE(glm::distance(a.position, b.position) < 1.0e-4f);
    REQUIRE(std::abs(a.speed - b.speed) < 1.0e-4f);
    REQUIRE((a.gap == b.gap || std::abs(a.gap - b.gap) < 1.0e-4f));
    REQUIRE(std::abs(a.target_speed - b.target_speed) < 1.0e-4f);
  }
}
