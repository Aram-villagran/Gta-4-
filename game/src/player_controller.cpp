#include "liberty/game/player_controller.hpp"

#include <optional>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

namespace liberty::game {

namespace {

constexpr float kRadius = 0.35f;
constexpr float kHalfHeight = 0.55f;
constexpr float kMass = 80.0f;

constexpr float kMoveSpeed = 5.5f;
constexpr float kJumpSpeed = 5.0f;

constexpr float kGroundRayLength = 1.0f;
constexpr float kGroundRayFraction = 0.96f;
constexpr float kGroundNormalY = 0.7f;

}  // namespace

PlayerController::PlayerController(physics::PhysicsWorld& world,
                                   const glm::vec3& spawn)
    : world_(&world),
      body_(world.add_upright_capsule(kRadius, kHalfHeight, spawn, kMass)) {}

void PlayerController::update(const PlayerInput& input, float dt) {
  (void)dt;  // La gravedad y la integración las gestiona Jolt en step().

  glm::vec2 move = input.move;
  const float move_length = glm::length(move);
  if (move_length > 1.0f) {
    move /= move_length;
  }

  const glm::vec3 current_velocity = world_->linear_velocity(body_);
  glm::vec3 target_velocity(move.x * kMoveSpeed, current_velocity.y,
                            move.y * kMoveSpeed);

  const glm::vec3 origin = world_->position(body_);
  const auto hit = world_->raycast(origin, glm::vec3(0.0f, -1.0f, 0.0f),
                                   kGroundRayLength, body_);
  grounded_ = hit.has_value() && hit->normal.y > kGroundNormalY &&
              hit->fraction * kGroundRayLength <= kGroundRayFraction;

  if (grounded_ && input.jump) {
    target_velocity.y = kJumpSpeed;
  }

  world_->set_linear_velocity(body_, target_velocity);
}

glm::vec3 PlayerController::position() const {
  return world_->position(body_);
}

glm::vec3 PlayerController::velocity() const {
  return world_->linear_velocity(body_);
}

bool PlayerController::grounded() const { return grounded_; }

physics::BodyId PlayerController::body() const { return body_; }

}  // namespace liberty::game
