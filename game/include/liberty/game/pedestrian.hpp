#pragma once

#include <vector>

#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/physics/physics_world.hpp"

namespace liberty::game {

class VehicleController;

/// Peatón mínimo con ruta fija y ceda el paso [PROPUESTO].
///
/// No es la IA de peatones de P4: no percibe más que un vehículo, no tiene
/// memoria ni utilidad. Camina por una polilínea en ping-pong a velocidad
/// constante y, si un vehículo se acerca a su posición con línea de visión
/// libre y tiempo hasta el choque menor que `kYieldTimeToCollision`, retrocede
/// al punto seguro más cercano de la ruta y espera. Al pasar el vehículo,
/// reanuda.
///
/// El cuerpo es una cápsula vertical movida por velocidad (sin animación ni
/// esqueleto). Un punto de la ruta es seguro si está fuera de la calzada
/// (`|x| >= kRoadHalfWidth + kCurbMargin`).
class PedestrianController {
 public:
  static constexpr float kCapsuleRadius = 0.35f;
  static constexpr float kCapsuleHalfHeight = 0.55f;
  static constexpr float kCenterHeight = kCapsuleHalfHeight + kCapsuleRadius;
  static constexpr float kRoadHalfWidth = 4.0f;
  static constexpr float kCurbMargin = 0.5f;
  static constexpr float kWalkSpeed = 1.40f;
  /// Distancia al vehículo por encima de la cual no se le presta atención.
  static constexpr float kNoticeDistance = 26.0f;
  /// Tiempo hasta el choque por debajo del cual se cede el paso.
  static constexpr float kYieldTimeToCollision = 3.0f;
  /// Tiempo hasta el choque por encima del cual se reanuda la marcha.
  static constexpr float kResumeTimeToCollision = 5.0f;

  PedestrianController(physics::PhysicsWorld& world,
                       std::vector<glm::vec2> route, float speed = kWalkSpeed);

  /// Avanza un paso con conocimiento del vehículo. Debe llamarse antes de
  /// `PhysicsWorld::step`.
  void update(const VehicleController& vehicle, float dt);
  /// Ruta sin ceda el paso (peatones fuera de la calzada).
  void update(float dt);

  [[nodiscard]] glm::vec3 position() const;
  [[nodiscard]] physics::BodyId body() const;
  /// Cierto mientras cede el paso a un vehículo.
  [[nodiscard]] bool yielding() const;

 private:
  void walk_route();
  void drive_towards(const glm::vec2& target);
  void stop();
  [[nodiscard]] bool threat_from(const VehicleController& vehicle,
                                 float time_to_collision) const;
  [[nodiscard]] glm::vec2 safe_point() const;
  [[nodiscard]] glm::vec2 flat_position() const;

  physics::PhysicsWorld* world_;
  physics::BodyId body_;
  std::vector<glm::vec2> route_;
  float speed_;
  std::size_t target_index_ = 1;
  int direction_ = 1;
  bool yielding_ = false;
};

}  // namespace liberty::game
