#pragma once

#include <limits>

namespace liberty::game {

/// Parámetros del Intelligent Driver Model [PROPUESTO].
struct IdmConfig {
  float desired_speed = 13.9f;         // m/s
  float time_headway = 1.4f;           // s
  float minimum_gap = 2.0f;            // m
  float max_acceleration = 1.5f;       // m/s²
  float comfortable_deceleration = 2.0f;  // m/s²
  float max_deceleration = 8.0f;       // m/s²
  float delta = 4.0f;                  // exponente de la curva de velocidad libre
};

/// Aceleración deseada de un vehículo que sigue a otro [PROPUESTO].
///
/// Sin líder acelera hacia la velocidad deseada; con líder reparte su esfuerzo
/// entre alcanzar esa velocidad y mantener una separación que crece con la
/// velocidad (`mínima + tiempo de paso · v`). `gap` es la distancia libre hasta
/// el parachoques del líder y `leader_speed` su velocidad a lo largo de la
/// ruta. Con separación nula o negativa devuelve la frenada máxima.
class IdmModel {
 public:
  explicit IdmModel(const IdmConfig& config = IdmConfig{});

  [[nodiscard]] float acceleration(
      float speed, float gap = std::numeric_limits<float>::infinity(),
      float leader_speed = 0.0f) const;

  [[nodiscard]] const IdmConfig& config() const;
  void set_desired_speed(float desired_speed);

 private:
  IdmConfig config_;
};

}  // namespace liberty::game
