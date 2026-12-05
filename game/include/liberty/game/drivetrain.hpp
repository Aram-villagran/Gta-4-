#pragma once

#include "liberty/game/vehicle_config.hpp"

namespace liberty::game {

/// Tren motriz con curva de par y caja de cambios automática.
///
/// No simula el vehículo: el llamante entrega la velocidad longitudinal y el
/// acelerador, y recibe el par total en el eje motriz. Debe invocarse antes de
/// `world.step(dt)` una vez por paso fijo.
///
/// La caja sube de marcha al superar `upshift_rpm` y baja al caer por debajo de
/// `downshift_rpm`. Durante `shift_time` segundos el par entregado es cero.
class Drivetrain {
 public:
  explicit Drivetrain(const VehicleConfig& config);

  /// throttle [0,1]; speed en m/s (puede ser negativo). Devuelve el par total
  /// en el eje motriz en Nm. Se llama antes de world.step().
  float update(float throttle, float speed, float dt);

  /// Vuelve al estado inicial: primera marcha, régimen de ralentí y sin par.
  void reset();

  [[nodiscard]] int gear() const;
  [[nodiscard]] float rpm() const;
  [[nodiscard]] float wheel_torque() const;
  [[nodiscard]] bool shifting() const;

 private:
  VehicleConfig config_;
  int gear_ = 1;
  float rpm_ = 0.0f;
  float wheel_torque_ = 0.0f;
  float shift_timer_ = 0.0f;
};

}  // namespace liberty::game
