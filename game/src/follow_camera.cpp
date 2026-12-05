#include "liberty/game/follow_camera.hpp"

#include <algorithm>
#include <cmath>
#include <optional>

namespace liberty::game {

FollowCamera::FollowCamera(physics::PhysicsWorld& world, float desired_distance,
                           float collision_margin, physics::BodyId ignore)
    : world_(&world),
      desired_distance_(desired_distance),
      collision_margin_(collision_margin),
      ignore_(ignore),
      current_distance_(desired_distance) {}

void FollowCamera::update(const glm::vec3& target, float yaw, float pitch,
                          float dt) {
  target_ = target;

  const float cos_pitch = std::cos(pitch);
  direction_ = glm::vec3(std::sin(yaw) * cos_pitch, std::sin(pitch),
                         std::cos(yaw) * cos_pitch);

  // Sin tiempo no se sondea ni se corrige la distancia.
  if (dt <= 0.0f) {
    return;
  }

  float allowed = desired_distance_;
  const std::optional<physics::RayHit> hit =
      world_->raycast(target_, direction_, desired_distance_, ignore_);
  if (hit.has_value()) {
    allowed = std::max(
        hit->fraction * desired_distance_ - collision_margin_, 0.5f);
  }

  if (allowed < current_distance_) {
    // Ante una penetracion se acerca de golpe, sin interpolar.
    current_distance_ = allowed;
  } else {
    // Al liberar el obstaculo recupera distancia de forma suavizada.
    current_distance_ += (allowed - current_distance_) *
                         std::min(1.0f, 12.0f * dt);
  }
}

CameraPose FollowCamera::pose() const {
  CameraPose result;
  result.position = target_ + direction_ * current_distance_;
  result.target = target_;
  return result;
}

float FollowCamera::distance() const { return current_distance_; }

}  // namespace liberty::game
