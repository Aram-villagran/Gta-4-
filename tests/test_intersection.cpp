#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <cmath>
#include <limits>
#include <vector>

#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/intersection_fsm.hpp"
#include "liberty/game/road_network.hpp"
#include "liberty/game/traffic_fleet.hpp"
#include "liberty/game/traffic_signal.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

using liberty::game::IntersectionFsm;
using liberty::game::IntersectionFsmConfig;
using liberty::game::IntersectionState;
using liberty::game::LaneId;
using liberty::game::RoadNetwork;
using liberty::game::SignalState;
using liberty::game::TrafficCarSpawn;
using liberty::game::TrafficFleet;
using liberty::game::TrafficSignal;
using liberty::game::TrafficSignalConfig;
using liberty::game::VehicleConfig;
using liberty::physics::PhysicsWorld;

constexpr float kStep = 1.0f / 60.0f;
// Semiancho de la caja del cruce: separación de carril (1,75 m) más media
// anchura del coche (0,90 m). La línea de parada queda fuera de esa caja.
constexpr float kBoxHalfWidth = 2.65f;
constexpr float kInfinity = std::numeric_limits<float>::infinity();

void add_ground(PhysicsWorld& world) {
  world.add_static_box(glm::vec3(800.0f, 0.5f, 800.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

/// Cruce con brazos cortos de aproximación y salidas largas, para que los
/// coches que cruzan no bloqueen a los siguientes.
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

}  // namespace

TEST_CASE("semaforo: el ciclo alterna verde, ambar y rojo", "[signal]") {
  TrafficSignal signal({{0, 2}, {4, 6}}, quick_cycle());

  REQUIRE(signal.phase_count() == 2);
  REQUIRE(signal.controls(0));
  REQUIRE(signal.controls(4));
  REQUIRE_FALSE(signal.controls(1));
  // Un carril que no pertenece a ninguna fase no está controlado.
  REQUIRE(signal.state(1) == SignalState::Green);

  REQUIRE(signal.state(0) == SignalState::Green);
  REQUIRE(signal.state(2) == SignalState::Green);
  REQUIRE(signal.state(4) == SignalState::Red);
  REQUIRE(signal.phase() == 0);

  // Verde 8 s: a los 8,5 s la fase está en ámbar y la otra sigue en rojo.
  for (int i = 0; i < 510; ++i) {
    signal.update(kStep);
  }
  REQUIRE(signal.state(0) == SignalState::Amber);
  REQUIRE(signal.state(4) == SignalState::Red);

  // A los 10,5 s hay rojo general: nadie tiene verde.
  for (int i = 0; i < 120; ++i) {
    signal.update(kStep);
  }
  REQUIRE(signal.state(0) == SignalState::Red);
  REQUIRE(signal.state(4) == SignalState::Red);

  // A los 11,1 s la segunda fase ya está en verde.
  for (int i = 0; i < 36; ++i) {
    signal.update(kStep);
  }
  REQUIRE(signal.state(4) == SignalState::Green);
  REQUIRE(signal.state(0) == SignalState::Red);
  REQUIRE(signal.phase() == 1);

  // Tiempo hasta el próximo verde del carril 0: el resto de la fase 1 más el
  // rojo general ya pasados, más la fase 0 entera... debe ser positivo y no
  // superar un ciclo completo.
  const float wait = signal.time_to_green(0);
  REQUIRE(wait > 0.0f);
  REQUIRE(wait <= 22.0f);
  REQUIRE(signal.time_to_green(4) == 0.0f);
}

// Regresión GAME-1..4: pedir la misma preempción cada tick no debe acumular
// +priority_hold por tick (el retén original crecía sin límite real hasta
// chocar con priority_max en vez de simplemente refrescarse), y cambiar de
// eje mientras el otro está en verde nunca debe saltar directo a verde.
TEST_CASE("semaforo: la preempcion refresca el reten sin acumularlo y nunca salta a verde", "[signal]") {
  TrafficSignalConfig config = quick_cycle();
  config.priority_hold = 8.0f;
  config.priority_max = 24.0f;
  TrafficSignal signal({{0, 2}, {4, 6}}, config);

  // El carril 0 ya está en su verde natural: toma la preempción directo.
  signal.request_priority(0);
  REQUIRE(signal.priority_active());
  REQUIRE(signal.priority_remaining() == 8.0f);
  for (int i = 0; i < 300; ++i) {
    signal.request_priority(0);
    REQUIRE(signal.priority_remaining() <= config.priority_max);
  }
  REQUIRE(signal.priority_remaining() == 8.0f);

  // Pide el otro eje (carril 4) mientras el 0 sigue en verde: no debe saltar
  // directo, tiene que cortar a ámbar y pasar por el todo-rojo del resto del
  // segmento antes de dar verde al carril 4.
  signal.request_priority(4);
  REQUIRE_FALSE(signal.priority_active());
  REQUIRE(signal.state(0) == SignalState::Amber);
  REQUIRE(signal.state(4) == SignalState::Red);
  for (int i = 0; i < 200 && !signal.priority_active(); ++i) {
    signal.update(kStep);
    const bool double_green = signal.state(0) == SignalState::Green && signal.state(4) == SignalState::Green;
    REQUIRE_FALSE(double_green);
  }
  REQUIRE(signal.priority_active());
  REQUIRE(signal.state(4) == SignalState::Green);
  REQUIRE(signal.state(0) == SignalState::Red);
}

TEST_CASE("semaforo: la flota se detiene en la linea roja", "[signal]") {
  PhysicsWorld world;
  add_ground(world);
  const CrossFixture fixture = CrossFixture{};

  // La fase 0 es este-oeste, así que el carril norte arranca en rojo.
  TrafficSignal signal({{fixture.east_in, fixture.west_in},
                        {fixture.north_in, fixture.south_in}},
                       quick_cycle());
  TrafficFleet fleet(world, fixture.network, VehicleConfig{},
                     {{fixture.north_in, 20.0f, 10.0f}}, [&] {
                       liberty::game::TrafficFleetConfig config;
                       config.signal = &signal;
                       config.stop_line_offset = kBoxHalfWidth;
                       return config;
                     }());

  // La parada se mide desde el morro: centro a mitad de coche más 0,6 m.
  const float stop_limit =
      fixture.network.lane(fixture.north_in).length -
      (kBoxHalfWidth + VehicleConfig{}.half_extents.z + 0.6f);
  float max_progress_while_red = 0.0f;
  for (int step = 0; step < 600; ++step) {  // 10 s, antes de su verde
    fleet.update(kStep);
    if (signal.state(fixture.north_in) != SignalState::Green) {
      max_progress_while_red =
          std::max(max_progress_while_red, fleet.car_progress(0));
    }
  }

  REQUIRE(max_progress_while_red <= stop_limit + 0.5f);
  REQUIRE(fleet.car_speed(0) < 0.5f);
  REQUIRE(fleet.crossings(0) == 0);
  REQUIRE(fleet.red_crossings(0) == 0);
  REQUIRE(fleet.intersection_state(0) == IntersectionState::Wait);

  // Cuando le llega el verde, cruza.
  bool crossed = false;
  for (int step = 0; step < 60 * 30 && !crossed; ++step) {
    fleet.update(kStep);
    crossed = fleet.crossings(0) > 0;
  }
  REQUIRE(crossed);
  REQUIRE(fleet.red_crossings(0) == 0);
}

TEST_CASE("semaforo: nadie cruza en rojo en un ciclo completo", "[signal]") {
  PhysicsWorld world;
  add_ground(world);
  const CrossFixture fixture = CrossFixture{};

  TrafficSignal signal({{fixture.north_in, fixture.south_in},
                        {fixture.east_in, fixture.west_in}},
                       quick_cycle());

  std::vector<TrafficCarSpawn> spawns;
  for (const LaneId lane :
       {fixture.north_in, fixture.south_in, fixture.east_in, fixture.west_in}) {
    spawns.push_back({lane, 10.0f});
    spawns.push_back({lane, 30.0f});
  }
  liberty::game::TrafficFleetConfig config;
  config.signal = &signal;
  config.stop_line_offset = kBoxHalfWidth;
  TrafficFleet fleet(world, fixture.network, VehicleConfig{}, spawns, config);

  // Un coche que espera en rojo no puede asomar el morro a la caja del cruce:
  // otro eje podría estar pasando y el hueco lateral desaparecería.
  const float half_length = VehicleConfig{}.half_extents.z;
  float min_center_gap = kInfinity;
  float max_wait_over_stop = -kInfinity;
  for (int step = 0; step < 60 * 180; ++step) {  // 3 minutos
    fleet.update(kStep);
    for (std::size_t i = 0; i < fleet.car_count(); ++i) {
      for (std::size_t j = i + 1; j < fleet.car_count(); ++j) {
        min_center_gap = std::min(
            min_center_gap,
            glm::length(fleet.car_position(i) - fleet.car_position(j)));
      }
      const LaneId lane = fleet.car_lane(i);
      if (fleet.intersection_state(i) != IntersectionState::Wait ||
          !signal.controls(lane)) {
        continue;
      }
      const float stop_limit =
          fixture.network.lane(lane).length - kBoxHalfWidth - half_length;
      max_wait_over_stop =
          std::max(max_wait_over_stop, fleet.car_progress(i) - stop_limit);
    }
  }

  std::size_t crossings = 0;
  std::size_t red = 0;
  for (std::size_t i = 0; i < fleet.car_count(); ++i) {
    crossings += fleet.crossings(i);
    red += fleet.red_crossings(i);
  }

  REQUIRE(max_wait_over_stop <= 0.5f);
  REQUIRE(crossings >= 8);
  REQUIRE(red == 0);
  REQUIRE(min_center_gap > 2.0f);
}

// Regresión: un coche comprometido con el verde que queda parado por su líder
// antes de la línea sigue fuera del cruce. Si vuelve a arrancar con el semáforo
// en rojo, el paso debe contar como violación (antes `Cross` lo dejaba pasar).
TEST_CASE("semaforo: parado antes de la linea no queda comprometido", "[signal]") {
  const CrossFixture fixture = CrossFixture{};
  TrafficSignal signal({{fixture.north_in, fixture.south_in},
                        {fixture.east_in, fixture.west_in}},
                       quick_cycle());
  IntersectionFsmConfig config;
  config.stop_line_offset = kBoxHalfWidth;
  IntersectionFsm fsm(&signal, config);

  // Verde y sin distancia para frenar: entra en estado Cross con el morro justo
  // antes de la línea.
  const float lane_length = fixture.network.lane(fixture.north_in).length;
  const float progress =
      lane_length - kBoxHalfWidth - config.front_offset - 0.05f;
  static_cast<void>(
      fsm.update(fixture.network, fixture.north_in, progress, 12.0f, kStep));
  REQUIRE(fsm.state() == IntersectionState::Cross);

  // El líder lo detiene antes de la línea mientras el semáforo cambia a rojo.
  for (int i = 0; i < 700; ++i) {
    signal.update(kStep);
  }
  REQUIRE(signal.state(fixture.north_in) == SignalState::Red);
  REQUIRE(fsm.update(fixture.network, fixture.north_in, progress, 0.0f,
                     kStep) == 0.0f);
  REQUIRE(fsm.state() == IntersectionState::Wait);

  // Al arrancar de nuevo en rojo, el cruce se contabiliza como violación.
  static_cast<void>(
      fsm.update(fixture.network, fixture.north_in, progress, 12.0f, kStep));
  REQUIRE(fsm.state() == IntersectionState::Approach);
  static_cast<void>(fsm.update(fixture.network, fixture.north_in + 1, 0.0f,
                               12.0f, kStep));
  REQUIRE(fsm.crossings() == 1);
  REQUIRE(fsm.red_crossings() == 1);
}

TEST_CASE("semaforo: el vehiculo de emergencia se lleva el verde", "[signal]") {
  PhysicsWorld world;
  add_ground(world);
  const CrossFixture fixture = CrossFixture{};

  // Arranca con verde para este-oeste; la emergencia viene por el norte.
  TrafficSignal signal({{fixture.east_in, fixture.west_in},
                        {fixture.north_in, fixture.south_in}},
                       quick_cycle());
  REQUIRE(signal.state(fixture.north_in) == SignalState::Red);

  TrafficCarSpawn ambulance{fixture.north_in, 20.0f, 12.0f, true};
  liberty::game::TrafficFleetConfig config;
  config.signal = &signal;
  config.stop_line_offset = kBoxHalfWidth;
  config.emergency_range = 60.0f;
  TrafficFleet fleet(world, fixture.network, VehicleConfig{},
                     {ambulance, {fixture.east_in, 10.0f, 8.0f}}, config);

  REQUIRE(fleet.is_emergency(0));
  REQUIRE_FALSE(fleet.is_emergency(1));

  // La preempción nunca salta directo a verde: corta el verde este-oeste a
  // ámbar ya mismo y dejar que el resto del segmento (ámbar + todo-rojo)
  // transcurra antes de dar el verde al norte (GAME-1..4).
  fleet.update(kStep);
  REQUIRE_FALSE(signal.priority_active());
  REQUIRE(signal.state(fixture.east_in) == SignalState::Amber);
  REQUIRE(signal.state(fixture.north_in) == SignalState::Red);

  // Ámbar (2 s) + todo-rojo (1 s) del eje este-oeste a 60 Hz.
  for (int step = 0; step < 200 && !signal.priority_active(); ++step) {
    fleet.update(kStep);
    const bool double_green = signal.state(fixture.east_in) == SignalState::Green &&
                              signal.state(fixture.north_in) == SignalState::Green;
    REQUIRE_FALSE(double_green);
  }
  REQUIRE(signal.priority_active());
  REQUIRE(signal.state(fixture.north_in) == SignalState::Green);
  REQUIRE(signal.state(fixture.east_in) == SignalState::Red);

  // Cruza sin violaciones y el coche lateral queda detenido en su línea.
  bool crossed = false;
  for (int step = 0; step < 60 * 30 && !crossed; ++step) {
    fleet.update(kStep);
    crossed = fleet.crossings(0) > 0;
  }
  REQUIRE(crossed);
  REQUIRE(fleet.red_crossings(0) == 0);
  REQUIRE(fleet.car_progress(1) <
          fixture.network.lane(fixture.east_in).length - 0.5f);
}

// Regresión: un coche que ve el ámbar con distancia de sobra se detiene en la
// línea en lugar de seguir a fondo y comprometerse a cruzar al final.
TEST_CASE("cruce: con ambar y distancia para frenar se detiene", "[signal]") {
  RoadNetwork network;
  const auto a = network.add_node(glm::vec2(0.0f, 0.0f));
  const auto b = network.add_node(glm::vec2(0.0f, 200.0f));
  const LaneId lane = network.add_lane(a, b);

  TrafficSignalConfig config;
  config.green = 1.0f;
  config.amber = 120.0f;  // ámbar largo: el coche lo ve todo el recorrido
  config.all_red = 1.0f;
  TrafficSignal signal({{lane}}, config);
  for (int i = 0; i < 90; ++i) {
    signal.update(kStep);
  }
  REQUIRE(signal.state(lane) == SignalState::Amber);

  liberty::game::IntersectionFsmConfig fsm_config;
  liberty::game::IntersectionFsm fsm(&signal, fsm_config);
  const float line = 200.0f - (fsm_config.stop_line_offset +
                               fsm_config.front_offset);
  float progress = 0.0f;
  float speed = 13.0f;
  for (int i = 0; i < 60 * 60; ++i) {
    const float limit = fsm.update(network, lane, progress, speed, kStep);
    // Cinemática simple: acelera a 2 m/s², frena hasta 6 m/s².
    const float target = std::min(13.0f, limit);
    speed = target < speed ? std::max(speed - 6.0f * kStep, target)
                           : std::min(speed + 2.0f * kStep, target);
    progress += speed * kStep;
    REQUIRE(progress < line);
  }
  REQUIRE(fsm.state() == IntersectionState::Wait);
  REQUIRE(speed <= fsm_config.stop_speed);
}
