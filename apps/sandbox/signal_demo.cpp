#include "signal_demo.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <limits>
#include <vector>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/intersection_fsm.hpp"
#include "liberty/game/road_network.hpp"
#include "liberty/game/traffic_fleet.hpp"
#include "liberty/game/traffic_signal.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

using liberty::game::IntersectionState;
using liberty::game::LaneId;
using liberty::game::RoadNetwork;
using liberty::game::SignalState;
using liberty::game::TrafficCarSpawn;
using liberty::game::TrafficFleet;
using liberty::game::TrafficFleetConfig;
using liberty::game::TrafficSignal;
using liberty::game::VehicleConfig;
using liberty::physics::PhysicsWorld;

constexpr float kStep = 1.0f / 60.0f;
constexpr float kInfinity = std::numeric_limits<float>::infinity();
constexpr int kTenMinutes = 10 * 60 * 60;

/// Semiancho de la caja del cruce: separación de carril (1,75 m) más media
/// anchura del coche (0,90 m). La línea de parada queda fuera de esa caja.
constexpr float kBoxHalfWidth = 2.65f;

void add_ground(PhysicsWorld& world, float half_z) {
  world.add_static_box(glm::vec3(1200.0f, 0.5f, half_z),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

/// Circuito de 1,5 km que pasa dos veces por el nodo central: una de norte a
/// sur y otra de este a oeste. Así un mismo coche alterna entre las dos fases
/// del semáforo sin necesitar dos circuitos que se crucen.
struct CrossLoop {
  RoadNetwork network;
  LaneId ns_in = 0;   // aproximación norte-sur (fase 0)
  LaneId ew_in = 0;   // aproximación este-oeste (fase 1)
  LaneId ns_out = 0;  // salida sur
  LaneId ew_out = 0;  // salida oeste
  LaneId east_leg = 0;
  LaneId west_turn = 0;

  CrossLoop() {
    const auto center = network.add_node(glm::vec2(0.0f, 0.0f));
    const auto north = network.add_node(glm::vec2(0.0f, 60.0f));
    const auto south = network.add_node(glm::vec2(0.0f, -60.0f));
    const auto east_far = network.add_node(glm::vec2(200.0f, -60.0f));
    const auto east_mid = network.add_node(glm::vec2(200.0f, 0.0f));
    const auto east = network.add_node(glm::vec2(60.0f, 0.0f));
    const auto west = network.add_node(glm::vec2(-60.0f, 0.0f));
    const auto west_far = network.add_node(glm::vec2(-60.0f, -200.0f));
    const auto south_west = network.add_node(glm::vec2(-200.0f, -200.0f));
    const auto north_west = network.add_node(glm::vec2(-200.0f, 60.0f));

    ns_in = network.add_lane(north, center, -1.75f);
    ns_out = network.add_lane(center, south, -1.75f);
    const LaneId south_leg = network.add_lane(south, east_far, -1.75f);
    const LaneId south_east_leg =
        network.add_lane(east_far, east_mid, -1.75f);
    east_leg = network.add_lane(east_mid, east, -1.75f);
    ew_in = network.add_lane(east, center, -1.75f);
    ew_out = network.add_lane(center, west, -1.75f);
    const LaneId west_leg = network.add_lane(west, west_far, -1.75f);
    const LaneId west_south_leg =
        network.add_lane(west_far, south_west, -1.75f);
    west_turn = network.add_lane(south_west, north_west, -1.75f);
    const LaneId north_leg = network.add_lane(north_west, north, -1.75f);

    network.connect(ns_in, ns_out);
    network.connect(ns_out, south_leg);
    network.connect(south_leg, south_east_leg);
    network.connect(south_east_leg, east_leg);
    network.connect(east_leg, ew_in);
    network.connect(ew_in, ew_out);
    network.connect(ew_out, west_leg);
    network.connect(west_leg, west_south_leg);
    network.connect(west_south_leg, west_turn);
    network.connect(west_turn, north_leg);
    network.connect(north_leg, ns_in);
  }
};

/// Escenario 1: ocho coches, diez minutos, semáforo de dos fases con el mismo
/// ciclo rápido de los tests. Mide cruces, violaciones, espera y separación.
void crossing_scenario(int& failures) {
  PhysicsWorld world;
  add_ground(world, 600.0f);
  const CrossLoop loop;

  liberty::game::TrafficSignalConfig quick;
  quick.green = 8.0f;
  quick.amber = 2.0f;
  quick.all_red = 1.0f;
  TrafficSignal signal({{loop.ns_in}, {loop.ew_in}}, quick);

  std::vector<TrafficCarSpawn> spawns{
      {loop.ns_in, 15.0f},  {loop.ns_in, 45.0f},  {loop.ew_in, 15.0f},
      {loop.ew_in, 45.0f},  {loop.ns_out, 20.0f}, {loop.west_turn, 100.0f},
      {loop.ew_out, 20.0f}, {loop.east_leg, 60.0f},
  };
  TrafficFleetConfig config;
  config.signal = &signal;
  config.stop_line_offset = kBoxHalfWidth;
  TrafficFleet fleet(world, loop.network, VehicleConfig{}, spawns, config);

  float min_center_gap = kInfinity;
  double wait_seconds = 0.0;
  double update_ns = 0.0;

  for (int step = 0; step < kTenMinutes; ++step) {
    const auto start = std::chrono::steady_clock::now();
    fleet.update(kStep);
    update_ns += static_cast<double>(
        std::chrono::duration_cast<std::chrono::nanoseconds>(
            std::chrono::steady_clock::now() - start)
            .count());
    for (std::size_t i = 0; i < fleet.car_count(); ++i) {
      if (fleet.intersection_state(i) == IntersectionState::Wait) {
        wait_seconds += static_cast<double>(kStep);
      }
      for (std::size_t j = i + 1; j < fleet.car_count(); ++j) {
        min_center_gap = std::min(
            min_center_gap,
            glm::length(fleet.car_position(i) - fleet.car_position(j)));
      }
    }
  }

  std::size_t crossings = 0;
  std::size_t red = 0;
  for (std::size_t i = 0; i < fleet.car_count(); ++i) {
    crossings += fleet.crossings(i);
    red += fleet.red_crossings(i);
  }
  const double respect =
      crossings == 0 ? 0.0
                     : 1.0 - static_cast<double>(red) /
                                 static_cast<double>(crossings);
  const double average_wait =
      crossings == 0 ? 0.0 : wait_seconds / static_cast<double>(crossings);

  std::printf(
      "semaforo: cruce coches=8 pasos=%d cruces=%zu rojos=%zu respeto=%.3f "
      "espera_media=%.2fs separacion_min=%.2fm paso=%.1fus\n",
      kTenMinutes, crossings, red, respect, average_wait,
      static_cast<double>(min_center_gap),
      update_ns / (1000.0 * static_cast<double>(kTenMinutes)));

  if (red != 0 || respect < 0.95 || crossings < 40 ||
      average_wait > 20.0 || min_center_gap <= 2.0f) {
    ++failures;
  }
}

/// Escenario 2: el vehículo de emergencia llega en rojo. Mide cuánto tarda en
/// ponerse verde su carril y comprueba que cruza sin violación mientras el
/// coche transversal se detiene fuera de la caja.
void emergency_scenario(int& failures) {
  PhysicsWorld world;
  add_ground(world, 600.0f);
  const CrossLoop loop;

  liberty::game::TrafficSignalConfig quick;
  quick.green = 8.0f;
  quick.amber = 2.0f;
  quick.all_red = 1.0f;
  TrafficSignal signal({{loop.ew_in}, {loop.ns_in}}, quick);

  TrafficCarSpawn ambulance{loop.ns_in, 20.0f, 12.0f, true};
  TrafficFleetConfig config;
  config.signal = &signal;
  config.stop_line_offset = kBoxHalfWidth;
  config.emergency_range = 60.0f;
  TrafficFleet fleet(world, loop.network, VehicleConfig{},
                     {ambulance, {loop.ew_in, 10.0f, 8.0f}}, config);

  int steps_to_green = -1;
  for (int step = 0; step < 60 * 30; ++step) {
    fleet.update(kStep);
    if (steps_to_green < 0 && signal.state(loop.ns_in) == SignalState::Green) {
      steps_to_green = step + 1;
    }
  }

  const double green_time =
      static_cast<double>(steps_to_green) * static_cast<double>(kStep);
  // El morro del transversal debe quedar fuera de la caja del cruce.
  const float cross_stop = loop.network.lane(loop.ew_in).length -
                           kBoxHalfWidth - VehicleConfig{}.half_extents.z;

  std::printf(
      "semaforo: emergencia paso_a_verde=%.2fs cruces=%zu rojos=%zu "
      "transversal_progreso=%.2fm limite=%.2fm\n",
      green_time, fleet.crossings(0), fleet.red_crossings(0),
      static_cast<double>(fleet.car_progress(1)),
      static_cast<double>(cross_stop));

  if (steps_to_green < 0 || green_time > 1.0 || fleet.red_crossings(0) != 0 ||
      fleet.crossings(0) == 0 || fleet.car_progress(1) > cross_stop) {
    ++failures;
  }
}

}  // namespace

int run_signal_metrics() {
  int failures = 0;
  crossing_scenario(failures);
  emergency_scenario(failures);
  return failures == 0 ? 0 : 2;
}
