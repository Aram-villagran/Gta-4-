#pragma once

#include <cstddef>

#include "liberty/game/road_network.hpp"
#include "liberty/game/traffic_signal.hpp"

namespace liberty::game {

/// Fase del vehículo respecto a una intersección controlada.
enum class IntersectionState { Approach, Wait, Cross, Exit };

struct IntersectionFsmConfig {
  float front_offset = 2.0f;      // m del centro del vehículo al morro
  float stop_margin = 0.6f;       // m entre el morro y la línea al detenerse
  float stop_line_offset = 2.6f;  // m del final del carril a la línea de parada
  float decel = 3.0f;             // m/s², frenada al aproximarse a la línea
  float stop_speed = 0.5f;        // m/s por debajo de la cual se considera detenido
};

/// Máquina de estados de un vehículo ante una intersección semaforizada.
///
/// `update` devuelve el límite de velocidad que la intersección impone en ese
/// paso; el resto lo decide el seguidor de carril. Estados:
///
/// - **Approach**: avanza; si el semáforo está en verde cruza, y si está en
///   rojo o ámbar frenó para detenerse en la línea cuando todavía puede.
/// - **Wait**: detenido en la línea hasta que el carril reciba verde. La parada
///   se mide desde el morro, no desde el centro: el coche queda entero antes de
///   la línea y no invade el cruce.
/// - **Cross**: cruzando con verde (o con ámbar ya sin distancia para parar).
///   Si un líder lo detiene antes de la línea, vuelve a **Wait** y, si el
///   semáforo ya está en rojo, el cruce posterior cuenta como violación.
/// - **Exit**: ya en la continuación; no impone límite.
///
/// Cuenta los cruces de la línea y, entre ellos, los hechos en rojo. Un carril
/// que el semáforo no controla se considera siempre en verde.
class IntersectionFsm {
 public:
  IntersectionFsm() = default;
  explicit IntersectionFsm(const TrafficSignal* signal,
                           const IntersectionFsmConfig& config = {});

  /// Límite de velocidad impuesto por la intersección (m/s).
  float update(const RoadNetwork& network, LaneId lane, float progress,
               float speed, float dt);

  [[nodiscard]] IntersectionState state() const;
  [[nodiscard]] std::size_t crossings() const;
  [[nodiscard]] std::size_t red_crossings() const;
  [[nodiscard]] const TrafficSignal* signal() const;

 private:
  const TrafficSignal* signal_ = nullptr;
  IntersectionFsmConfig config_{};
  IntersectionState state_ = IntersectionState::Approach;
  LaneId lane_ = 0;
  bool bound_ = false;
  /// Color con el que el vehículo se comprometió a cruzar.
  SignalState committed_ = SignalState::Green;
  /// Si cruzase la línea en este instante, sería una violación.
  bool violation_pending_ = false;
  // Vio ámbar o rojo con distancia para detenerse: se queda frenando aunque
  // después ya no le alcance la distancia de confort.
  bool stop_committed_ = false;
  bool last_controlled_ = false;
  std::size_t crossings_ = 0;
  std::size_t red_crossings_ = 0;
};

}  // namespace liberty::game
