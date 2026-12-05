#pragma once

#include "liberty/game/vehicle_config.hpp"

namespace liberty::game {

/// Estado instantaneo de un neumatico respecto al suelo.
struct TireInput {
  float slip_ratio = 0.0f;
  float slip_angle = 0.0f;   // rad
  float normal_load = 0.0f;  // N
  float friction_scale = 1.0f;  // multiplica mu (daño, superficie)
};

/// Fuerza que el neumatico transmite a la rueda, en el marco de la rueda.
struct TireForce {
  float longitudinal = 0.0f;  // N, positivo hacia delante
  float lateral = 0.0f;       // N, positivo hacia la derecha
};

/// Pacejka simplificado ("magic formula" sin terminos de caida).
///
/// Fx0 = D * sin(C * atan(Bx * slip_ratio))
/// Fy0 = D * sin(C * atan(By * tan(slip_angle)))
/// con D = mu * Fz y C = tire_shape. Las rigideces Bx/By se derivan de los
/// picos objetivo (tire_peak_slip_ratio / tire_peak_slip_angle) para que la
/// fuerza maxima caiga en ellos; tire_longitudinal_stiffness y
/// tire_cornering_stiffness quedan como rigidez nominal de respaldo cuando el
/// pico no es utilizable (pico nulo, fuera de rango o tire_shape <= 1, caso en
/// el que la curva no tiene maximo interior). La resultante se limita al
/// circulo de friccion de radio D.
class TireModel {
 public:
  explicit TireModel(const VehicleConfig& config);
  [[nodiscard]] TireForce evaluate(const TireInput& input) const;

 private:
  VehicleConfig config_;
};

}  // namespace liberty::game
