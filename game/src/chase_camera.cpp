#include "liberty/game/chase_camera.hpp"

#include <algorithm>
#include <cmath>

namespace liberty::game {

namespace {

constexpr float kPi = 3.14159265358979323846f;
// Rango en el que la cámara se alinea con el coche [1/s]. Más bajo = más
// perezosa; 4 deja ~0,25 s de retardo sin marear en curvas.
constexpr float kYawFollowRate = 4.0f;
constexpr float kCollisionMargin = 0.3f;

float wrap_angle(float angle) {
  while (angle > kPi) {
    angle -= 2.0f * kPi;
  }
  while (angle < -kPi) {
    angle += 2.0f * kPi;
  }
  return angle;
}

}  // namespace

ChaseCamera::ChaseCamera(physics::PhysicsWorld& world,
                         const VehicleController& vehicle, float distance,
                         float height, float pitch)
    : vehicle_(&vehicle),
      follow_(world, distance, kCollisionMargin, vehicle.body()),
      height_(height),
      pitch_(pitch) {}

void ChaseCamera::update(float dt) {
  // La dirección de FollowCamera apunta del objetivo hacia la cámara; para
  // quedar detrás del coche, la guiñada es la del vehículo más pi.
  const float target_yaw = vehicle_->heading() + kPi;
  if (!initialized_) {
    yaw_ = wrap_angle(target_yaw);
    initialized_ = true;
  } else if (dt > 0.0f) {
    // Se acumula sin normalizar: `sin`/`cos` no lo necesitan y evitar el salto
    // de +pi a -pi mantiene el contrato de `yaw()` legible.
    const float delta = wrap_angle(target_yaw - yaw_);
    yaw_ += delta * std::min(1.0f, kYawFollowRate * dt);
  }

  const glm::vec3 target =
      vehicle_->position() + glm::vec3(0.0f, height_, 0.0f);
  follow_.update(target, yaw_, pitch_, dt);
}

CameraPose ChaseCamera::pose() const { return follow_.pose(); }

float ChaseCamera::distance() const { return follow_.distance(); }

float ChaseCamera::yaw() const { return yaw_; }

}  // namespace liberty::game
