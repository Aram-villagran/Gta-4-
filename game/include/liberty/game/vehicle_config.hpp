#pragma once

#include <array>

#include <glm/vec3.hpp>

namespace liberty::game {

/// Parámetros de un vehículo de referencia tipo sedán [PROPUESTO].
///
/// Las cifras son objetivos de diseño de LIBERTY, no datos internos del juego
/// original. Se calibran con las mediciones EV-E-001/002/003 cuando exista una
/// captura de referencia legítima.
struct VehicleConfig {
  // Chasis
  float mass = 1400.0f;  // kg
  glm::vec3 half_extents{0.90f, 0.45f, 2.00f};
  float center_of_mass_height = 0.45f;  // sobre el centro del chasis

  // Ruedas y suspensión
  float wheel_radius = 0.33f;
  float wheelbase = 2.60f;
  float track_width = 1.55f;
  float suspension_rest_length = 0.30f;
  float suspension_stiffness = 32000.0f;  // N/m por rueda
  float suspension_damping = 3200.0f;     // Ns/m por rueda
  // Inercia de rueda más transmisión reflejada (no solo el neumático).
  float wheel_inertia = 10.0f;  // kg m^2

  // Motor y transmisión
  float idle_rpm = 850.0f;
  float max_rpm = 6500.0f;
  float peak_torque = 335.0f;       // Nm
  float peak_torque_rpm = 4200.0f;
  float final_drive = 3.70f;
  float drive_efficiency = 0.85f;
  std::array<float, 6> gear_ratios{3.60f, 2.30f, 1.60f, 1.20f, 0.95f, 0.78f};
  float upshift_rpm = 5900.0f;
  float downshift_rpm = 1800.0f;
  float shift_time = 0.25f;  // s sin par durante el cambio

  // Frenos y dirección
  float max_brake_torque = 4700.0f;  // Nm totales
  float front_brake_bias = 0.62f;
  float max_steer_angle = 0.60f;  // rad
  float steer_rate = 2.80f;       // rad/s

  // Neumáticos
  float tire_friction = 1.00f;
  float tire_peak_slip_ratio = 0.12f;
  float tire_peak_slip_angle = 0.14f;       // rad
  float tire_longitudinal_stiffness = 12.0f;  // B longitudinal
  float tire_cornering_stiffness = 9.0f;      // B lateral
  float tire_shape = 1.35f;                   // C de la magic formula
  float rolling_resistance = 0.015f;

  bool rear_wheel_drive = true;
};

}  // namespace liberty::game
