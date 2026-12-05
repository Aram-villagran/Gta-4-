#pragma once

#include <glm/vec3.hpp>

#include "liberty/physics/physics_world.hpp"

namespace liberty::game {

/// Posicion y punto al que mira la camara en un instante dado.
struct CameraPose {
  glm::vec3 position{0.0f};
  glm::vec3 target{0.0f};
};

/// Camara de seguimiento en tercera persona con colision.
///
/// - `yaw` y `pitch` en radianes: la direccion del objetivo hacia la camara es
///   `(sin(yaw)*cos(pitch), sin(pitch), cos(yaw)*cos(pitch))`.
/// - Al alejarse del objetivo la camara vuelve a su distancia deseada de forma
///   suavizada; al encontrar un obstaculo se acerca de inmediato para no
///   penetrarlo.
/// - Sin asignaciones dinamicas, sin estado estatico y sin reloj de pared.
class FollowCamera {
 public:
  FollowCamera(physics::PhysicsWorld& world, float desired_distance = 5.0f,
               float collision_margin = 0.3f,
               physics::BodyId ignore = physics::BodyId{});

  /// Avanza la camara hacia la pose que corresponde a `target`, `yaw` y
  /// `pitch`. Con `dt <= 0` conserva la distancia actual y solo actualiza la
  /// direccion.
  void update(const glm::vec3& target, float yaw, float pitch, float dt);

  [[nodiscard]] CameraPose pose() const;

  [[nodiscard]] float distance() const;

 private:
  liberty::physics::PhysicsWorld* world_;
  float desired_distance_;
  float collision_margin_;
  liberty::physics::BodyId ignore_;
  float current_distance_;
  glm::vec3 direction_{0.0f, 0.0f, 1.0f};
  // Almacena el ultimo objetivo recibido para poder devolverlo en pose();
  // el contrato de `pose()` lo exige y no se puede reconstruir solo con
  // direction_ y current_distance_.
  glm::vec3 target_{0.0f};
};

}  // namespace liberty::game
