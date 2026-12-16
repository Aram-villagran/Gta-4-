#include "liberty/game/vehicle_interaction.hpp"

#include <algorithm>
#include <cmath>

#include <glm/geometric.hpp>
#include <glm/gtc/quaternion.hpp>

namespace liberty::game {

namespace {

constexpr float kDoorLateralMargin = 0.45f;  // holgura entre chasis y cápsula
constexpr float kDoorLongitudinal = 0.20f;   // hacia el eje delantero
constexpr float kGroundProbeHeight = 0.50f;
constexpr float kGroundProbeLength = 5.0f;

}  // namespace

VehicleInteraction::VehicleInteraction(physics::PhysicsWorld& world,
                                       VehicleController& vehicle,
                                       PlayerController& player)
    : world_(&world), vehicle_(&vehicle), player_(&player) {}

bool VehicleInteraction::driving() const { return driving_; }

glm::vec3 VehicleInteraction::door_position() const {
  const VehicleConfig& config = vehicle_->config();
  const glm::quat rotation = world_->rotation(vehicle_->body());
  // La puerta queda fuera del chasis con sitio para la cápsula del jugador:
  // media anchura real del coche, su radio y la holgura de pie.
  const glm::vec3 door_local(
      -(config.half_extents.x + PlayerController::kCapsuleRadius +
        kDoorLateralMargin),
      -config.half_extents.y, kDoorLongitudinal);
  const glm::vec3 door = vehicle_->position() + rotation * door_local;

  // La altura se toma del suelo real bajo la puerta, no del centro del chasis:
  // así la cápsula queda apoyada también en pendientes suaves.
  const glm::vec3 probe(door.x, vehicle_->position().y + kGroundProbeHeight,
                        door.z);
  const auto hit = world_->raycast(probe, glm::vec3(0.0f, -1.0f, 0.0f),
                                   kGroundProbeLength, vehicle_->body());
  const float ground = hit.has_value() ? hit->point.y : door.y - 1.0f;
  return glm::vec3(door.x, ground + PlayerController::kCenterHeight, door.z);
}

bool VehicleInteraction::can_enter() const {
  if (driving_) {
    return false;
  }
  const glm::vec3 target = door_position();
  const glm::vec3 player = player_->position();
  const glm::vec2 flat_delta(player.x - target.x, player.z - target.z);
  return glm::length(flat_delta) <= kEnterRadius &&
         std::abs(player.y - target.y) <= kEnterRadius;
}

bool VehicleInteraction::enter() {
  if (!can_enter()) {
    return false;
  }
  world_->set_body_active(player_->body(), false);
  driving_ = true;
  return true;
}

bool VehicleInteraction::exit() {
  if (!driving_) {
    return false;
  }
  const glm::vec3 target = door_position();
  world_->set_body_active(player_->body(), true);
  world_->set_transform(player_->body(), target);
  world_->set_linear_velocity(player_->body(), glm::vec3(0.0f));
  driving_ = false;
  return true;
}

}  // namespace liberty::game
