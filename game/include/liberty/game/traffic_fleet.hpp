#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <limits>
#include <memory>
#include <vector>

#include <glm/vec3.hpp>

#include "liberty/game/idm.hpp"
#include "liberty/traffic/intersection_preemption_fsm.hpp"
#include "liberty/traffic/traffic_lod_solver.hpp"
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
  /// Nivel LOD vigente del coche según `TrafficLodSolver` (P3.5).
  [[nodiscard]] traffic::LodTier car_lod_tier(std::size_t index) const;
  /// Presupuesto LOD consumido en el último tick (topes 40 FULL + 60 SIMPLIFIED).
  [[nodiscard]] std::uint32_t lod_used_full() const;
  [[nodiscard]] std::uint32_t lod_used_simplified() const;
  /// Fase actual del coordinador de preempción P3.4.
  [[nodiscard]] traffic::SignalPhase preempt_phase() const;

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
    traffic::LodTier lod_tier = traffic::LodTier::Data;
  };

  /// Foto de carril/avance/velocidad fijada al abrir el tick. Los mandos de
  /// todos los coches se calculan contra esta foto, no contra el estado que
  /// ya hayan actualizado los procesados antes en el mismo bucle.
  struct CarSnapshot {
    LaneId lane = 0;
    float progress = 0.0f;
    float velocity_x = 0.0f;
    float velocity_z = 0.0f;
  };

  /// Distancia por la ruta desde `from` hasta `to`; infinita si `to` no está
  /// por delante dentro de las continuaciones alcanzables.
  [[nodiscard]] float route_gap(const CarSnapshot& from,
                                const CarSnapshot& to) const;

  void compute_command(std::size_t index, float dt);

  /// Actualiza en cada tick los niveles LOD (P3.5) y la preempción de
  /// emergencias (P3.4) sin asignar memoria: el solver y la FSM viven como
  /// miembros prealocados y las muestras salen de un array fijo.
  void update_lod_and_preemption(float dt);

  physics::PhysicsWorld* world_;
  const RoadNetwork* network_;
  TrafficFleetConfig config_;
  std::vector<Car> cars_;
  std::vector<CarSnapshot> snapshots_;
  traffic::TrafficLodSolver lod_solver_;
  traffic::IntersectionPreemptionFsm preempt_fsm_;
  std::array<traffic::EmergencyApproachSample, 64> preempt_samples_{};
  // Cadencia de `TrafficLodSolver::should_step_tier`: cada coche se salta su
  // paso de IA (no la física) salvo que le toque este tick según su nivel.
  std::uint32_t tick_index_ = 0U;
};

}  // namespace liberty::game
