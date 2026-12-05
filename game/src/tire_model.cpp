#include "liberty/game/tire_model.hpp"

#include <algorithm>
#include <cmath>

namespace liberty::game {
namespace {

constexpr float kPi = 3.14159265358979323846f;
constexpr float kHalfPi = 1.57079632679489661923f;
// Se deja un margen minimo dentro de +-pi/2: el float mas cercano a pi/2 queda
// ligeramente por encima del valor real, donde tan() cambia de signo, y eso
// invertiria la fuerza lateral justo en el limite.
constexpr float kSlipAngleLimit = kHalfPi - 1.0e-4f;

/// Rigidez B para la que el pico de D * sin(C * atan(B * x)) cae en |x| = peak_x.
/// sin(C * atan(u)) se maximiza cuando C * atan(u) = pi/2, es decir
/// u = tan(pi / (2C)); por tanto B = tan(pi / (2C)) / peak_x.
[[nodiscard]] float stiffness_for_peak(const float shape, const float peak_x,
                                       const float fallback) noexcept {
  // Con C <= 1 la curva no alcanza el maximo interior (solo satura), y un pico
  // nulo o no finito no sirve como objetivo: se usa la rigidez nominal.
  if (!(shape > 1.0f) || !(peak_x > 0.0f)) {
    return fallback;
  }
  const float peak_argument = std::tan(kPi / (2.0f * shape));
  if (!std::isfinite(peak_argument) || !(peak_argument > 0.0f)) {
    return fallback;
  }
  const float stiffness = peak_argument / peak_x;
  if (!std::isfinite(stiffness) || !(stiffness > 0.0f)) {
    return fallback;
  }
  return stiffness;
}

}  // namespace

TireModel::TireModel(const VehicleConfig& config) : config_(config) {}

TireForce TireModel::evaluate(const TireInput& input) const {
  TireForce force{};

  const float load = std::max(input.normal_load, 0.0f);
  const float friction_scale =
      std::clamp(input.friction_scale, 0.0f, 1.0f);
  const float peak_force =
      config_.tire_friction * friction_scale * load;
  if (!(peak_force > 0.0f)) {
    return force;
  }

  const float shape = config_.tire_shape;
  const float stiffness_x = stiffness_for_peak(
      shape, config_.tire_peak_slip_ratio, config_.tire_longitudinal_stiffness);

  // El pico lateral objetivo es un angulo; la variable de la formula es
  // By * tan(slip_angle), asi que la pendiente objetivo es tan(peak_angle).
  float lateral_peak_argument = 0.0f;
  if (config_.tire_peak_slip_angle > 0.0f &&
      config_.tire_peak_slip_angle < kHalfPi) {
    lateral_peak_argument = std::tan(config_.tire_peak_slip_angle);
  }
  const float stiffness_y = stiffness_for_peak(
      shape, lateral_peak_argument, config_.tire_cornering_stiffness);

  const float longitudinal_free =
      peak_force * std::sin(shape * std::atan(stiffness_x * input.slip_ratio));

  const float slip_angle =
      std::clamp(input.slip_angle, -kSlipAngleLimit, kSlipAngleLimit);
  const float lateral_free =
      peak_force * std::sin(shape * std::atan(stiffness_y * std::tan(slip_angle)));

  // Circulo de friccion: la resultante no puede superar mu * Fz.
  const float magnitude = std::sqrt(longitudinal_free * longitudinal_free +
                                    lateral_free * lateral_free);
  if (magnitude > peak_force) {
    const float scale = peak_force / magnitude;
    force.longitudinal = longitudinal_free * scale;
    force.lateral = lateral_free * scale;
    return force;
  }

  force.longitudinal = longitudinal_free;
  force.lateral = lateral_free;
  return force;
}

}  // namespace liberty::game
