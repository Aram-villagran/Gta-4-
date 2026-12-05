#pragma once

#include <array>
#include <cstddef>
#include <cstdint>

namespace liberty::game {

/// Zonas de daño del vehículo. El índice de `wheel_grip_scale` y el mapa de
/// puntos locales se documentan en TESTING §4.2.
enum class DamageZone : std::uint8_t {
  front = 0,
  rear,
  left,
  right,
  engine,
  count
};

/// Estado de daño por zonas y sus efectos sobre el vehículo [PROPUESTO].
///
/// Cada impacto aporta daño según su velocidad de cierre normal: por debajo de
/// `kImpactThreshold` no hay daño y a partir de `kFullImpactSpeed` cada golpe
/// aporta `kDamagePerFullImpact`. Los impactos se acumulan hasta saturar la
/// zona en 1. Los efectos son simples y monótonos: el motor pierde par, la
/// dirección pierde ángulo y se desvía hacia el lado dañado, y la adherencia de
/// cada rueda cae con el daño de su zona.
///
/// El daño solo se acumula: no hay reparación ni deformación visual.
class VehicleDamage {
 public:
  static constexpr std::size_t kZoneCount =
      static_cast<std::size_t>(DamageZone::count);
  static constexpr float kImpactThreshold = 2.0f;   // m/s, roce sin daño
  static constexpr float kFullImpactSpeed = 22.0f;  // m/s (~80 km/h)
  static constexpr float kDamagePerFullImpact = 0.5f;
  static constexpr float kMaxSteerPull = 0.10f;  // rad
  static constexpr float kMinGripScale = 0.30f;

  /// `closing_speed` es la velocidad relativa normal en m/s.
  void add_impact(DamageZone zone, float closing_speed);
  void clear();

  [[nodiscard]] float zone(DamageZone zone) const;
  /// Media de las cinco zonas, en [0, 1].
  [[nodiscard]] float total() const;

  [[nodiscard]] float torque_scale() const;   // multiplica el par máximo
  [[nodiscard]] float steer_scale() const;    // multiplica el ángulo máximo
  [[nodiscard]] float steer_pull() const;     // rad, positivo a la derecha
  /// Ruedas: 0 delantera izquierda, 1 delantera derecha, 2 trasera izquierda,
  /// 3 trasera derecha.
  [[nodiscard]] float wheel_grip_scale(int wheel_index) const;

 private:
  std::array<float, kZoneCount> zones_{};
};

}  // namespace liberty::game
