#pragma once

#include <cstddef>
#include <limits>
#include <memory>
#include <vector>

#include <glm/vec3.hpp>

#include "liberty/game/idm.hpp"
#include "liberty/game/intersection_fsm.hpp"
#include "liberty/game/lane_follower.hpp"
#include "liberty/game/road_network.hpp"
#include "liberty/game/traffic_signal.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/physics/physics_world.hpp"

namespace liberty::game {

/// Posición inicial de un vehículo de tráfico dentro de la red.
struct TrafficCarSpawn {
  LaneId lane = 0;
  float progress = 0.0f;      // m desde el inicio del carril
  float initial_speed = 0.0f;  // m/s a lo largo del carril (0 = parado)
  /// Vehículo de emergencia: pide preempción del semáforo al aproximarse.
  bool emergency = false;
};

struct TrafficFleetConfig {
  /// Horizonte con el que la aceleración del IDM se traduce en velocidad
  /// objetivo del seguidor de carril (1 s: la respuesta del coche es más lenta
  /// que la del modelo, pero sigue siendo monótona).
  float idm_horizon = 1.0f;
  /// Distancia entre centros que se descuenta para obtener la separación libre
  /// entre parachoques (dos semilongitudes de 2 m).
  float car_length = 4.0f;
  /// Semáforo que gobierna las intersecciones de la red; puede ser nulo.
  TrafficSignal* signal = nullptr;
  /// Distancia del final de cada carril de aproximación a la línea de parada:
  /// el semiancho de la caja del cruce. Los vehículos esperan enteros fuera de
  /// ella para no invadir el paso transversal.
  float stop_line_offset = 2.6f;
  /// Distancia al final del carril a partir de la cual un vehículo de
  /// emergencia pide preempción.
  float emergency_range = 60.0f;
};

/// Flota de vehículos IA sobre una `RoadNetwork` [PROPUESTO].
///
/// Cada vehículo combina `LaneFollower` (dirección y límite de carril) con
/// `IdmModel` (separación con el líder). En cada paso primero se calculan los
/// mandos de todos los coches con el estado actual y después se actualizan y se
/// avanza la física una vez, de modo que el orden de iteración no altera el
/// resultado. El líder es el vehículo más cercano por delante a lo largo de la
/// ruta (mismo carril o continuaciones).
class TrafficFleet {
 public:
  TrafficFleet(physics::PhysicsWorld& world, const RoadNetwork& network,
               const VehicleConfig& vehicle_config,
               const std::vector<TrafficCarSpawn>& spawns,
               const TrafficFleetConfig& config = TrafficFleetConfig{});

  /// Calcula los mandos y avanza vehículos y física un paso fijo.
  void update(float dt);

  [[nodiscard]] std::size_t car_count() const;
  [[nodiscard]] glm::vec3 car_position(std::size_t index) const;
  [[nodiscard]] float car_speed(std::size_t index) const;
  [[nodiscard]] LaneId car_lane(std::size_t index) const;
  [[nodiscard]] float car_progress(std::size_t index) const;
  /// Separación libre (parachoques a parachoques) hasta el líder; infinita si
  /// no hay ninguno por delante.
  [[nodiscard]] float gap_ahead(std::size_t index) const;
  [[nodiscard]] float target_speed(std::size_t index) const;
  [[nodiscard]] std::size_t lane_changes(std::size_t index) const;
  [[nodiscard]] IntersectionState intersection_state(std::size_t index) const;
  [[nodiscard]] std::size_t crossings(std::size_t index) const;
  [[nodiscard]] std::size_t red_crossings(std::size_t index) const;
  [[nodiscard]] bool is_emergency(std::size_t index) const;
  [[nodiscard]] const VehicleController& vehicle(std::size_t index) const;

 private:
  struct Car {
    std::unique_ptr<VehicleController> vehicle;
    LaneFollower follower;
    IdmModel idm;
    VehicleInput input{};
    float gap = std::numeric_limits<float>::infinity();
    float leader_speed = 0.0f;
    float target_speed = 0.0f;
    LaneId last_lane = 0;
    std::size_t lane_changes = 0;
    IntersectionFsm fsm;
    bool emergency = false;
  };

  /// Distancia por la ruta desde `from` hasta `to`; infinita si `to` no está
  /// por delante dentro de las continuaciones alcanzables.
  [[nodiscard]] float route_gap(const Car& from, const Car& to) const;

  void compute_command(Car& car, float dt);

  physics::PhysicsWorld* world_;
  const RoadNetwork* network_;
  TrafficFleetConfig config_;
  std::vector<Car> cars_;
};

}  // namespace liberty::game
