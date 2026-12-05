#pragma once

#include <limits>

#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/road_network.hpp"
#include "liberty/game/vehicle_controller.hpp"

namespace liberty::game {

/// Parámetros del seguidor de carril [PROPUESTO].
struct LaneFollowerConfig {
  float lookahead_min = 4.0f;        // m, mira mínima por delante
  float lookahead_per_speed = 0.8f;  // s, mira proporcional a la velocidad
  float lookahead_max = 14.0f;       // m
  float steer_gain = 2.0f;           // mando por radian de error de rumbo
  float steer_rate = 8.0f;           // 1/s, suavizado del mando de dirección
  float speed_gain = 0.9f;           // acelerador por m/s de velocidad que falta
  float brake_gain = 0.7f;           // freno por m/s de exceso
  float overspeed_margin = 0.6f;     // m/s de holgura antes de frenar
  float turn_angle_threshold = 0.35f;  // rad de giro a partir del cual se frena
  float turn_speed = 5.0f;             // m/s, velocidad de paso por un giro
  float turn_decel = 3.0f;             // m/s², frenada al aproximarse a un giro
  float dead_end_margin = 2.0f;        // m, holgura de parada al final sin salida
};

/// Controlador que sigue un carril de `RoadNetwork` [PROPUESTO].
///
/// En cada paso proyecta la posición sobre el carril actual, elige un punto de
/// mira por delante según la velocidad, gira hacia él (persecución pura con
/// error de rumbo) y ajusta acelerador y freno para no superar el límite del
/// carril. Al llegar al final del carril pasa al primero de sus continuaciones;
/// qué giro tomar en una intersección es decisión de la FSM de P3.4.
///
/// No asigna memoria, no usa estado global y produce la misma salida para la
/// misma secuencia de entradas.
class LaneFollower {
 public:
  LaneFollower(const RoadNetwork& network, LaneId start_lane,
               float progress = 0.0f,
               const LaneFollowerConfig& config = LaneFollowerConfig{});

  /// Calcula el mando de un paso. `yaw` sigue la convención del vehículo
  /// (0 = +Z, positivo hacia +X) y `dt` es el paso fijo.
  VehicleInput update(const glm::vec3& position, const glm::vec3& velocity,
                      float yaw, float dt);

  [[nodiscard]] LaneId lane() const;
  [[nodiscard]] float progress() const;       // m desde el inicio del carril
  [[nodiscard]] float lateral_error() const;  // m, positivo a la izquierda
  [[nodiscard]] float heading_error() const;  // rad
  [[nodiscard]] float target_speed() const;   // m/s

  /// Límite adicional (por ejemplo, la velocidad del líder en P3.3). Se aplica
  /// junto al límite del carril y prevalece el menor.
  void set_speed_limit_override(float limit);

 private:
  [[nodiscard]] glm::vec2 aim_point(float s) const;
  void advance_to_containing_lane(const glm::vec2& position);
  [[nodiscard]] float upcoming_turn_speed() const;

  const RoadNetwork* network_;
  LaneFollowerConfig config_;
  LaneId lane_ = 0;
  float progress_ = 0.0f;
  float lateral_error_ = 0.0f;
  float heading_error_ = 0.0f;
  float target_speed_ = 0.0f;
  float steer_ = 0.0f;
  float speed_limit_override_ = std::numeric_limits<float>::max();
};

}  // namespace liberty::game
