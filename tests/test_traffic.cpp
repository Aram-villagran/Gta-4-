#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <limits>
#include <stdexcept>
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

namespace {

/// Mundo y red de un solo carril largo para los casos adversariales de flota.
struct LongLaneFixture {
  PhysicsWorld world;
  RoadNetwork network;
  LaneId lane = 0;
  LongLaneFixture() {
    add_long_ground(world);
    const auto start = network.add_node(glm::vec2(0.0f, 0.0f));
    const auto end = network.add_node(glm::vec2(0.0f, 10000.0f));
    lane = network.add_lane(start, end);
  }
};

bool fleet_state_finite(const TrafficFleet& fleet) {
  for (std::size_t i = 0; i < fleet.car_count(); ++i) {
    const glm::vec3 position = fleet.car_position(i);
    if (!std::isfinite(position.x) || !std::isfinite(position.y) ||
        !std::isfinite(position.z) || !std::isfinite(fleet.car_speed(i)) ||
        !std::isfinite(fleet.car_progress(i)) ||
        !std::isfinite(fleet.target_speed(i))) {
      return false;
    }
    const float gap = fleet.gap_ahead(i);
    if (std::isnan(gap) || gap == -kInfinity) {
      return false;
    }
  }
  return true;
}

}  // namespace

TEST_CASE("trafico adversarial: idm con entradas no finitas y fuera de rango",
          "[traffic][adversarial]") {
  const IdmModel idm;
  const float nan = std::numeric_limits<float>::quiet_NaN();

  CHECK(std::isfinite(idm.acceleration(5.0f, nan, 0.0f)));
  CHECK(std::isfinite(idm.acceleration(5.0f, -kInfinity, 0.0f)));
  CHECK(std::isfinite(idm.acceleration(5.0f, -10.0f, 0.0f)));
  CHECK(idm.acceleration(5.0f, -10.0f, 0.0f) ==
        -idm.config().max_deceleration);
  CHECK(std::isfinite(idm.acceleration(-3.0f, 10.0f, 0.0f)));
  CHECK(std::isfinite(idm.acceleration(nan, kInfinity, 0.0f)));
  CHECK(std::isfinite(idm.acceleration(nan, 10.0f, 0.0f)));
  CHECK(std::isfinite(idm.acceleration(kInfinity, kInfinity, 0.0f)));
  CHECK(std::isfinite(idm.acceleration(kInfinity, 10.0f, 0.0f)));
  CHECK(std::isfinite(idm.acceleration(5.0f, 10.0f, nan)));
  CHECK(std::isfinite(idm.acceleration(5.0f, 10.0f, kInfinity)));
  CHECK(std::isfinite(idm.acceleration(5.0f, 10.0f, -kInfinity)));

  IdmModel nan_desired;
  nan_desired.set_desired_speed(nan);
  CHECK(std::isfinite(nan_desired.acceleration(5.0f, kInfinity, 0.0f)));
  IdmModel inf_desired;
  inf_desired.set_desired_speed(kInfinity);
  CHECK(std::isfinite(inf_desired.acceleration(5.0f, kInfinity, 0.0f)));
  IdmModel neg_desired;
  neg_desired.set_desired_speed(-5.0f);
  CHECK(std::isfinite(neg_desired.acceleration(5.0f, kInfinity, 0.0f)));

  bool repeated_finite = true;
  for (int i = 0; i < 100; ++i) {
    repeated_finite = repeated_finite &&
                      std::isfinite(idm.acceleration(nan, nan, nan));
  }
  CHECK(repeated_finite);
}

TEST_CASE("trafico adversarial: flota con dt cero, negativo y menos infinito",
          "[traffic][adversarial]") {
  LongLaneFixture fixture;
  const std::vector<TrafficCarSpawn> spawns{{fixture.lane, 100.0f, 0.0f},
                                            {fixture.lane, 20.0f, 0.0f}};
  TrafficFleet fleet(fixture.world, fixture.network, VehicleConfig{}, spawns);
  for (int step = 0; step < 120; ++step) {
    fleet.update(kStep);
  }
  REQUIRE(fleet_state_finite(fleet));

  const std::array<float, 3> extreme_dts{0.0f, -1.0f, -kInfinity};
  for (const float dt : extreme_dts) {
    for (int repeat = 0; repeat < 10; ++repeat) {
      fleet.update(dt);
      CHECK(fleet_state_finite(fleet));
    }
  }
  for (int step = 0; step < 120; ++step) {
    fleet.update(kStep);
  }
  CHECK(fleet_state_finite(fleet));
  CHECK(fleet.car_count() == 2);
  CHECK(fleet.car_lane(0) == fixture.lane);
  CHECK(fleet.car_lane(1) == fixture.lane);
}

TEST_CASE("trafico adversarial: flota con dt no finito y enorme repetido",
          "[traffic][adversarial]") {
  const float nan = std::numeric_limits<float>::quiet_NaN();
  const std::array<float, 3> extreme_dts{nan, kInfinity, 1.0e30f};
  for (const float dt : extreme_dts) {
    LongLaneFixture fixture;
    const std::vector<TrafficCarSpawn> spawns{{fixture.lane, 100.0f, 0.0f},
                                              {fixture.lane, 20.0f, 0.0f}};
    TrafficFleet fleet(fixture.world, fixture.network, VehicleConfig{}, spawns);
    for (int step = 0; step < 60; ++step) {
      fleet.update(kStep);
    }
    REQUIRE(fleet_state_finite(fleet));
    for (int repeat = 0; repeat < 5; ++repeat) {
      fleet.update(dt);
    }
    CHECK(fleet_state_finite(fleet));
    for (int step = 0; step < 60; ++step) {
      fleet.update(kStep);
    }
    CHECK(fleet_state_finite(fleet));
    CHECK(fleet.car_count() == 2);
  }
}

TEST_CASE("trafico adversarial: spawns y configuracion extremos",
          "[traffic][adversarial]") {
  const float nan = std::numeric_limits<float>::quiet_NaN();
  SECTION("progress negativo e inicial negativa o NaN se acotan") {
    LongLaneFixture fixture;
    const std::vector<TrafficCarSpawn> spawns{{fixture.lane, -50.0f, -10.0f},
                                              {fixture.lane, 20.0f, nan}};
    TrafficFleet fleet(fixture.world, fixture.network, VehicleConfig{}, spawns);
    for (int step = 0; step < 60; ++step) {
      fleet.update(kStep);
    }
    CHECK(fleet_state_finite(fleet));
  }
  SECTION("progress enorme se acota al carril") {
    LongLaneFixture fixture;
    const std::vector<TrafficCarSpawn> spawns{{fixture.lane, 1.0e9f, 0.0f}};
    TrafficFleet fleet(fixture.world, fixture.network, VehicleConfig{}, spawns);
    fleet.update(kStep);
    CHECK(fleet_state_finite(fleet));
    CHECK(fleet.car_progress(0) >= 0.0f);
    CHECK(fleet.car_progress(0) <= 10000.0f);
  }
  SECTION("velocidad inicial infinita no deja estado no finito") {
    LongLaneFixture fixture;
    const std::vector<TrafficCarSpawn> spawns{{fixture.lane, 20.0f, kInfinity}};
    TrafficFleet fleet(fixture.world, fixture.network, VehicleConfig{}, spawns);
    fleet.update(kStep);
    CHECK(fleet_state_finite(fleet));
  }
  SECTION("horizonte idm NaN y longitud de coche NaN") {
    LongLaneFixture fixture;
    liberty::game::TrafficFleetConfig config;
    config.idm_horizon = nan;
    config.car_length = nan;
    config.emergency_range = nan;
    const std::vector<TrafficCarSpawn> spawns{{fixture.lane, 100.0f, 0.0f},
                                              {fixture.lane, 20.0f, 0.0f}};
    TrafficFleet fleet(fixture.world, fixture.network, VehicleConfig{}, spawns,
                       config);
    for (int step = 0; step < 60; ++step) {
      fleet.update(kStep);
    }
    CHECK(fleet_state_finite(fleet));
    CHECK(fleet.target_speed(0) >= 0.0f);
    CHECK(fleet.target_speed(1) >= 0.0f);
  }
  SECTION("horizonte idm negativo se acota a velocidad no negativa") {
    LongLaneFixture fixture;
    liberty::game::TrafficFleetConfig config;
    config.idm_horizon = -1.0f;
    const std::vector<TrafficCarSpawn> spawns{{fixture.lane, 100.0f, 0.0f}};
    TrafficFleet fleet(fixture.world, fixture.network, VehicleConfig{}, spawns,
                       config);
    for (int step = 0; step < 60; ++step) {
      fleet.update(kStep);
    }
    CHECK(fleet_state_finite(fleet));
    CHECK(fleet.target_speed(0) >= 0.0f);
  }
}

TEST_CASE("trafico adversarial: lane invalido lanza fuera de rango",
          "[traffic][adversarial]") {
  LongLaneFixture fixture;
  CHECK_THROWS_AS(fixture.network.lane(999), std::out_of_range);
  const std::vector<TrafficCarSpawn> spawns{{999, 0.0f, 0.0f}};
  CHECK_THROWS_AS(TrafficFleet(fixture.world, fixture.network, VehicleConfig{},
                               spawns),
                  std::out_of_range);
}

TEST_CASE("trafico adversarial: determinismo tras repetir dt extremos seguros",
          "[traffic][adversarial][determinism]") {
  const std::array<float, 3> extreme_dts{0.0f, -1.0f, -kInfinity};
  LongLaneFixture fixture_a;
  LongLaneFixture fixture_b;
  const std::vector<TrafficCarSpawn> spawns{{fixture_a.lane, 100.0f, 0.0f},
                                            {fixture_a.lane, 20.0f, 0.0f}};
  TrafficFleet fleet_a(fixture_a.world, fixture_a.network, VehicleConfig{}, spawns);
  TrafficFleet fleet_b(fixture_b.world, fixture_b.network, VehicleConfig{}, spawns);
  for (int step = 0; step < 60; ++step) {
    fleet_a.update(kStep);
    fleet_b.update(kStep);
  }
  for (const float dt : extreme_dts) {
    for (int repeat = 0; repeat < 20; ++repeat) {
      fleet_a.update(dt);
      fleet_b.update(dt);
    }
  }
  for (int step = 0; step < 60; ++step) {
    fleet_a.update(kStep);
    fleet_b.update(kStep);
  }
  REQUIRE(fleet_state_finite(fleet_a));
  REQUIRE(fleet_state_finite(fleet_b));
  for (std::size_t i = 0; i < fleet_a.car_count(); ++i) {
    CHECK(glm::distance(fleet_a.car_position(i), fleet_b.car_position(i)) <
          1.0e-4f);
    CHECK(std::abs(fleet_a.car_speed(i) - fleet_b.car_speed(i)) < 1.0e-4f);
    CHECK(std::abs(fleet_a.car_progress(i) - fleet_b.car_progress(i)) < 1.0e-4f);
  }
}
