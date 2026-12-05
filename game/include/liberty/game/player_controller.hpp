#pragma once

#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/physics/physics_world.hpp"

namespace liberty::game {

/// Entrada del jugador para un paso. `move.x` es derecha (+X) y `move.y` es
/// adelante (+Z).
struct PlayerInput {
  glm::vec2 move{0.0f};
  bool jump = false;
};

/// Controlador de un jugador-cápsula movido por velocidad.
///
/// No simula: el llamante debe invocar `update` y después `world.step(dt)` una
/// vez por paso fijo.
class PlayerController {
 public:
  static constexpr float kCapsuleRadius = 0.35f;
  static constexpr float kCapsuleHalfHeight = 0.55f;  // cilindro, sin tapas
  /// Altura del centro de la cápsula sobre el suelo cuando está apoyada.
  static constexpr float kCenterHeight =
      kCapsuleHalfHeight + kCapsuleRadius;

  PlayerController(physics::PhysicsWorld& world, const glm::vec3& spawn);
  void update(const PlayerInput& input, float dt);
  [[nodiscard]] glm::vec3 position() const;
  [[nodiscard]] glm::vec3 velocity() const;
  [[nodiscard]] bool grounded() const;
  [[nodiscard]] physics::BodyId body() const;

 private:
  liberty::physics::PhysicsWorld* world_;
  liberty::physics::BodyId body_;
  bool grounded_ = false;
};

}  // namespace liberty::game
