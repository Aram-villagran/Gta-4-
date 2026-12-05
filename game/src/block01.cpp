#include "liberty/game/block01.hpp"

#include <algorithm>
#include <cmath>
#include <utility>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>

namespace liberty::game {

namespace {

constexpr float kPi = 3.14159265358979323846f;
constexpr float kFollowYawRate = 6.0f;  // [1/s] giro de la cámara a pie
constexpr float kFollowPitch = 0.30f;
constexpr float kFollowTargetHeight = 0.55f;

float wrap_angle(float angle) {
  while (angle > kPi) {
    angle -= 2.0f * kPi;
  }
  while (angle < -kPi) {
    angle += 2.0f * kPi;
  }
  return angle;
}

/// Puente entre el aviso de contactos de la física y el vehículo.
void on_vehicle_contact(void* context,
                        const liberty::physics::ContactEvent& event) {
  static_cast<VehicleController*>(context)->handle_contact(event);
}

glm::vec3 car_spawn() {
  const VehicleConfig config;
  return glm::vec3(2.2f, config.wheel_radius + config.suspension_rest_length +
                              config.half_extents.y,
                   -14.0f);
}

}  // namespace

Block01::Block01()
    : vehicle_(world_, VehicleConfig{}, car_spawn()),
      player_(world_, glm::vec3(1.0f, 1.1f, -13.0f)),
      interaction_(world_, vehicle_, player_),
      crossing_(world_, std::vector<glm::vec2>{{-5.4f, 6.0f}, {5.4f, 6.0f}}),
      sidewalk_(world_, std::vector<glm::vec2>{{-5.4f, -22.0f},
                                               {-5.4f, 22.0f}}),
      chase_(world_, vehicle_),
      follow_(world_, 4.5f, 0.3f, player_.body()) {
  // Calzada de 8 m a lo largo de +Z, aceras a 0,12 m y fachadas en los bordes.
  boxes_.push_back({world_.add_static_box(glm::vec3(4.0f, 0.1f, 30.0f),
                                          glm::vec3(0.0f, -0.1f, 0.0f)),
                    glm::vec3(4.0f, 0.1f, 30.0f), BlockBoxKind::road});
  boxes_.push_back({world_.add_static_box(glm::vec3(1.6f, 0.12f, 30.0f),
                                          glm::vec3(-5.6f, 0.0f, 0.0f)),
                    glm::vec3(1.6f, 0.12f, 30.0f), BlockBoxKind::sidewalk});
  boxes_.push_back({world_.add_static_box(glm::vec3(1.6f, 0.12f, 30.0f),
                                          glm::vec3(5.6f, 0.0f, 0.0f)),
                    glm::vec3(1.6f, 0.12f, 30.0f), BlockBoxKind::sidewalk});
  boxes_.push_back({world_.add_static_box(glm::vec3(3.5f, 6.0f, 30.0f),
                                          glm::vec3(-10.7f, 6.0f, 0.0f)),
                    glm::vec3(3.5f, 6.0f, 30.0f), BlockBoxKind::building});
  boxes_.push_back({world_.add_static_box(glm::vec3(3.5f, 6.0f, 30.0f),
                                          glm::vec3(10.7f, 6.0f, 0.0f)),
                    glm::vec3(3.5f, 6.0f, 30.0f), BlockBoxKind::building});
  // Red de seguridad bajo la calzada: quien salga del extremo no cae al vacío.
  boxes_.push_back({world_.add_static_box(glm::vec3(120.0f, 0.5f, 120.0f),
                                          glm::vec3(0.0f, -0.65f, 0.0f)),
                    glm::vec3(120.0f, 0.5f, 120.0f), BlockBoxKind::ground});

  world_.set_contact_callback(&on_vehicle_contact, &vehicle_);
}

bool Block01::driving() const { return interaction_.driving(); }

const VehicleController& Block01::vehicle() const { return vehicle_; }

const PlayerController& Block01::player() const { return player_; }

const VehicleInteraction& Block01::interaction() const { return interaction_; }

const PedestrianController& Block01::crossing_pedestrian() const {
  return crossing_;
}

const PedestrianController& Block01::sidewalk_pedestrian() const {
  return sidewalk_;
}

const std::vector<BlockStaticBox>& Block01::static_boxes() const {
  return boxes_;
}

physics::PhysicsWorld& Block01::world() { return world_; }

const physics::PhysicsWorld& Block01::world() const { return world_; }

void Block01::update(const PlayerInput& on_foot, const VehicleInput& driving,
                     bool toggle_vehicle, float dt) {
  if (toggle_vehicle) {
    if (interaction_.driving()) {
      interaction_.exit();
    } else {
      interaction_.enter();
    }
  }

  VehicleInput vehicle_input{};
  if (interaction_.driving()) {
    vehicle_input = driving;
  }
  vehicle_.update(vehicle_input, dt);

  if (!interaction_.driving()) {
    player_.update(on_foot, dt);
    const glm::vec2 move = on_foot.move;
    if (glm::length(move) > 1.0e-3f) {
      const float desired_yaw = std::atan2(move.x, move.y) + kPi;
      foot_yaw_ +=
          wrap_angle(desired_yaw - foot_yaw_) * std::min(1.0f, kFollowYawRate * dt);
    }
  }

  crossing_.update(vehicle_, dt);
  sidewalk_.update(dt);
  world_.step(dt);
  update_cameras(dt);
}

void Block01::update_cameras(float dt) {
  if (interaction_.driving()) {
    chase_.update(dt);
    return;
  }
  const glm::vec3 target =
      player_.position() + glm::vec3(0.0f, kFollowTargetHeight, 0.0f);
  follow_.update(target, foot_yaw_, kFollowPitch, dt);
}

CameraPose Block01::camera_pose() const {
  return interaction_.driving() ? chase_.pose() : follow_.pose();
}

}  // namespace liberty::game
