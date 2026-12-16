#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <array>
#include <cmath>
#include <cstdint>
#include <limits>
#include <vector>

#include <glm/geometric.hpp>
#include <glm/gtc/quaternion.hpp>
#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/intersection_fsm.hpp"
#include "liberty/game/road_network.hpp"
#include "liberty/game/traffic_fleet.hpp"
#include "liberty/game/traffic_signal.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/physics/physics_world.hpp"
#include "liberty/traffic/intersection_preemption_fsm.hpp"

namespace {

using liberty::game::LaneId;
using liberty::game::RoadNetwork;
using liberty::game::TrafficCarSpawn;
using liberty::game::TrafficFleet;
using liberty::game::TrafficSignal;
using liberty::game::TrafficSignalConfig;
using liberty::game::VehicleConfig;
using liberty::physics::PhysicsWorld;

constexpr float kStep = 1.0f / 60.0f;
constexpr int kTotalSteps = 36000;  // 10 min a 60 Hz
constexpr float kBoxHalfWidth = 2.65f;
constexpr float kInfinity = std::numeric_limits<float>::infinity();

void add_ground(PhysicsWorld& world) {
  world.add_static_box(glm::vec3(800.0f, 0.5f, 800.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

/// Cruce de 4 brazos: aproximaciones cortas (60 m) y salidas largas (360 m).
struct CrossFixture {
  RoadNetwork network;
  LaneId north_in = 0;
  LaneId south_in = 0;
  LaneId east_in = 0;
  LaneId west_in = 0;

  CrossFixture() {
    const auto center = network.add_node(glm::vec2(0.0f, 0.0f));
    const auto north = network.add_node(glm::vec2(0.0f, 60.0f));
    const auto south = network.add_node(glm::vec2(0.0f, -60.0f));
    const auto east = network.add_node(glm::vec2(60.0f, 0.0f));
    const auto west = network.add_node(glm::vec2(-60.0f, 0.0f));
    const auto north_out = network.add_node(glm::vec2(0.0f, 360.0f));
    const auto south_out = network.add_node(glm::vec2(0.0f, -360.0f));
    const auto east_out = network.add_node(glm::vec2(360.0f, 0.0f));
    const auto west_out = network.add_node(glm::vec2(-360.0f, 0.0f));

    north_in = network.add_lane(north, center, -1.75f);
    south_in = network.add_lane(south, center, -1.75f);
    east_in = network.add_lane(east, center, -1.75f);
    west_in = network.add_lane(west, center, -1.75f);

    const LaneId north_exit = network.add_lane(center, north_out, -1.75f);
    const LaneId south_exit = network.add_lane(center, south_out, -1.75f);
    const LaneId east_exit = network.add_lane(center, east_out, -1.75f);
    const LaneId west_exit = network.add_lane(center, west_out, -1.75f);

    network.connect(north_in, south_exit);
    network.connect(south_in, north_exit);
    network.connect(east_in, west_exit);
    network.connect(west_in, east_exit);
  }
};

TrafficSignalConfig quick_cycle() {
  TrafficSignalConfig config;
  config.green = 8.0f;
  config.amber = 2.0f;
  config.all_red = 1.0f;
  return config;
}

void mix_hash(std::uint64_t& hash, std::uint64_t value) {
  hash ^= value + 0x9e3779b97f4a7c15ULL + (hash << 6U) + (hash >> 2U);
}

/// Separación en el plano XZ entre dos cajas orientadas (SAT). Positiva si
/// están separadas; negativa indica penetración. Sustituye al hueco entre
/// centros, que no distingue un roce de esquina de una colisión real.
float obb_gap_xz(const glm::quat& rotation_a, const glm::vec3& position_a,
                 const glm::quat& rotation_b, const glm::vec3& position_b,
                 const glm::vec2& half) {
  const glm::vec3 ax_a = rotation_a * glm::vec3(1.0f, 0.0f, 0.0f);
  const glm::vec3 az_a = rotation_a * glm::vec3(0.0f, 0.0f, 1.0f);
  const glm::vec3 ax_b = rotation_b * glm::vec3(1.0f, 0.0f, 0.0f);
  const glm::vec3 az_b = rotation_b * glm::vec3(0.0f, 0.0f, 1.0f);
  const glm::vec2 delta{position_a.x - position_b.x,
                        position_a.z - position_b.z};
  const std::array<glm::vec2, 4> axes{{{ax_a.x, ax_a.z}, {az_a.x, az_a.z},
                                       {ax_b.x, ax_b.z}, {az_b.x, az_b.z}}};
  float gap = -kInfinity;
  for (const glm::vec2& axis : axes) {
    const float distance = std::abs(delta.x * axis.x + delta.y * axis.y);
    const float reach_a =
        half.x * std::abs(ax_a.x * axis.x + ax_a.z * axis.y) +
        half.y * std::abs(az_a.x * axis.x + az_a.z * axis.y);
    const float reach_b =
        half.x * std::abs(ax_b.x * axis.x + ax_b.z * axis.y) +
        half.y * std::abs(az_b.x * axis.x + az_b.z * axis.y);
    gap = std::max(gap, distance - (reach_a + reach_b));
  }
  return gap;
}

struct GateResult {
  std::uint64_t hash = 0;
  std::size_t crossings = 0;
  std::size_t red_crossings = 0;
  float min_center_gap = kInfinity;
  float min_obb_gap = kInfinity;
  bool saw_all_red_clearance = false;
  // Afirmaciones directas sobre TrafficSignal (no sobre preempt_fsm_, que es
  // un árbitro de ejes aparte): nunca dos ejes en verde el mismo tick, y
  // siempre todo-rojo (TrafficSignal en Red para ambos ejes) entre un verde
  // y el siguiente de otro eje.
  bool saw_double_green = false;
  bool axis_switch_without_all_red = false;
};

GateResult run_gate_simulation() {
  PhysicsWorld world;
  add_ground(world);
  const CrossFixture fixture = CrossFixture{};

  TrafficSignal signal({{fixture.north_in, fixture.south_in},
                        {fixture.east_in, fixture.west_in}},
                       quick_cycle());

  std::vector<TrafficCarSpawn> spawns;
  for (const LaneId lane :
       {fixture.north_in, fixture.south_in, fixture.east_in, fixture.west_in}) {
    for (int slot = 0; slot < 10; ++slot) {
      const bool emergency = slot == 0;
      spawns.push_back({lane, 4.0f + 5.5f * static_cast<float>(slot), 0.0f, emergency});
    }
  }

  liberty::game::TrafficFleetConfig config;
  config.signal = &signal;
  config.stop_line_offset = kBoxHalfWidth;
  TrafficFleet fleet(world, fixture.network, VehicleConfig{}, spawns, config);

  GateResult result;
  result.hash = 1469598103934665603ULL;
  int axis_last_green = -1;  // -1 = ninguno, 0 = norte-sur, 1 = este-oeste
  bool saw_all_red_since_switch = true;
  for (int step = 0; step < kTotalSteps; ++step) {
    fleet.update(kStep);

    REQUIRE(fleet.lod_used_full() <= 40U);
    REQUIRE(fleet.lod_used_simplified() <= 60U);
    if (fleet.preempt_phase() == liberty::traffic::SignalPhase::AllRedClearance) {
      result.saw_all_red_clearance = true;
    }

    using liberty::game::SignalState;
    const bool ns_green = signal.state(fixture.north_in) == SignalState::Green;
    const bool ew_green = signal.state(fixture.east_in) == SignalState::Green;
    if (ns_green && ew_green) {
      result.saw_double_green = true;
    }
    if (signal.state(fixture.north_in) == SignalState::Red &&
        signal.state(fixture.east_in) == SignalState::Red) {
      saw_all_red_since_switch = true;
    }
    const int axis_now = ns_green ? 0 : (ew_green ? 1 : -1);
    if (axis_now != -1 && axis_now != axis_last_green) {
      if (axis_last_green != -1 && !saw_all_red_since_switch) {
        result.axis_switch_without_all_red = true;
      }
      axis_last_green = axis_now;
      saw_all_red_since_switch = false;
    }

    for (std::size_t i = 0; i < fleet.car_count(); ++i) {
      for (std::size_t j = i + 1; j < fleet.car_count(); ++j) {
        const glm::vec3 position_i = fleet.car_position(i);
        const glm::vec3 position_j = fleet.car_position(j);
        const float center_gap = glm::length(position_i - position_j);
        result.min_center_gap = std::min(result.min_center_gap, center_gap);
        if (center_gap < 5.0f) {
          const glm::vec3 half = VehicleConfig{}.half_extents;
          result.min_obb_gap = std::min(
              result.min_obb_gap,
              obb_gap_xz(world.rotation(fleet.vehicle(i).body()), position_i,
                         world.rotation(fleet.vehicle(j).body()), position_j,
                         glm::vec2(half.x, half.z)));
        }
      }
    }
  }

  for (std::size_t i = 0; i < fleet.car_count(); ++i) {
    result.crossings += fleet.crossings(i);
    result.red_crossings += fleet.red_crossings(i);
    const glm::vec3 position = fleet.car_position(i);
    mix_hash(result.hash,
             static_cast<std::uint64_t>(std::llround(position.x * 1000.0f)));
    mix_hash(result.hash,
             static_cast<std::uint64_t>(std::llround(position.z * 1000.0f)));
    mix_hash(result.hash, static_cast<std::uint64_t>(
                              std::llround(fleet.car_speed(i) * 1000.0f)));
    mix_hash(result.hash, static_cast<std::uint64_t>(fleet.crossings(i)));
  }
  return result;
}

}  // namespace

TEST_CASE("gate M2: 10 min determinista sin colisiones ni cruces en rojo", "[traffic][gate][m2]") {
  const GateResult first = run_gate_simulation();
  const GateResult second = run_gate_simulation();

  REQUIRE(first.red_crossings == 0);
  REQUIRE(first.crossings >= 40);
  // Con 40 coches hay roces de esquina; lo que no puede haber es penetración
  // real entre las cajas orientadas (SAT en XZ), no solo centros lejanos.
  CAPTURE(first.min_obb_gap, first.min_center_gap);
  REQUIRE(first.min_obb_gap > -0.05f);
  REQUIRE(first.min_center_gap > 1.5f);
  REQUIRE(first.saw_all_red_clearance);
  REQUIRE_FALSE(first.saw_double_green);
  REQUIRE_FALSE(first.axis_switch_without_all_red);
  REQUIRE(second.hash == first.hash);
  REQUIRE(second.red_crossings == 0);
  REQUIRE(second.crossings == first.crossings);
}
