#include "liberty/game/pedestrian.hpp"

#include <algorithm>
#include <cmath>
#include <limits>
#include <utility>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>

#include "liberty/game/vehicle_controller.hpp"

namespace liberty::game {

namespace {

constexpr float kMass = 80.0f;
constexpr float kArriveRadius = 0.25f;
constexpr float kSafeArriveRadius = 0.15f;
// Por debajo de esta velocidad de cierre el vehículo no se considera una
// amenaza (se aleja o está parado).
constexpr float kClosingSpeedFloor = 0.5f;

}  // namespace

PedestrianController::PedestrianController(physics::PhysicsWorld& world,
                                           std::vector<glm::vec2> route,
                                           float speed)
    : world_(&world),
      route_(std::move(route)),
      speed_(speed) {
  // Una ruta vacía no tiene punto de salida: se coloca en el origen y `update`
  // la deja inerte en vez de desreferenciar `front()`.
  const glm::vec2 start = route_.empty() ? glm::vec2(0.0f) : route_.front();
  body_ = world_->add_upright_capsule(
      kCapsuleRadius, kCapsuleHalfHeight,
      glm::vec3(start.x, kCenterHeight, start.y), kMass);
  if (route_.size() > 1) {
    target_index_ = 1;
  }
}

glm::vec3 PedestrianController::position() const {
  return world_->position(body_);
}

physics::BodyId PedestrianController::body() const { return body_; }

bool PedestrianController::yielding() const { return yielding_; }

glm::vec2 PedestrianController::flat_position() const {
  const glm::vec3 p = position();
  return glm::vec2(p.x, p.z);
}

void PedestrianController::update(const VehicleController& vehicle,
                                  float dt) {
  if (dt <= 0.0f || route_.size() < 2) {
    return;
  }

  // Histéresis: una vez cedido el paso, solo se reanuda cuando el vehículo deja
  // de acercarse o su tiempo hasta el choque vuelve a ser holgado.
  if (yielding_) {
    if (!threat_from(vehicle, kResumeTimeToCollision)) {
      yielding_ = false;
    }
  } else if (threat_from(vehicle, kYieldTimeToCollision)) {
    yielding_ = true;
  }

  if (yielding_) {
    const glm::vec2 safe = safe_point();
    if (glm::length(safe - flat_position()) <= kSafeArriveRadius) {
      stop();
    } else {
      drive_towards(safe);
    }
    return;
  }

  walk_route();
}

void PedestrianController::update(float dt) {
  if (dt <= 0.0f || route_.size() < 2) {
    return;
  }
  walk_route();
}

void PedestrianController::walk_route() {
  if (glm::length(route_[target_index_] - flat_position()) <= kArriveRadius) {
    // Ping-pong por la polilínea: al llegar a un extremo se invierte.
    if (target_index_ + 1 >= route_.size()) {
      direction_ = -1;
    } else if (target_index_ == 0) {
      direction_ = 1;
    }
    target_index_ = static_cast<std::size_t>(
        static_cast<int>(target_index_) + direction_);
  }
  drive_towards(route_[target_index_]);
}

void PedestrianController::drive_towards(const glm::vec2& target) {
  const glm::vec2 current = flat_position();
  const glm::vec2 delta = target - current;
  const float distance = glm::length(delta);

  glm::vec3 velocity = world_->linear_velocity(body_);
  if (distance > 1.0e-4f) {
    velocity.x = delta.x / distance * speed_;
    velocity.z = delta.y / distance * speed_;
  } else {
    velocity.x = 0.0f;
    velocity.z = 0.0f;
  }
  world_->set_linear_velocity(body_, velocity);
}

void PedestrianController::stop() {
  glm::vec3 velocity = world_->linear_velocity(body_);
  velocity.x = 0.0f;
  velocity.z = 0.0f;
  world_->set_linear_velocity(body_, velocity);
}

bool PedestrianController::threat_from(const VehicleController& vehicle,
                                       float time_to_collision) const {
  const glm::vec3 ped = position();
  const glm::vec3 car = vehicle.position();
  glm::vec3 to_ped = ped - car;
  to_ped.y = 0.0f;
  const float distance = glm::length(to_ped);
  if (distance > kNoticeDistance || distance < 1.0e-4f) {
    return false;
  }
  const glm::vec3 to_ped_unit = to_ped / distance;

  glm::vec3 car_velocity = vehicle.velocity();
  car_velocity.y = 0.0f;
  const float closing = glm::dot(car_velocity, to_ped_unit);
  if (closing < kClosingSpeedFloor) {
    return false;
  }

  // Línea de visión: el primer cuerpo que corta el rayo debe ser el vehículo.
  const auto hit = world_->raycast(ped, (car - ped) / glm::length(car - ped),
                                   distance, body_);
  if (!hit.has_value() || hit->body.value != vehicle.body().value) {
    return false;
  }

  return distance / closing < time_to_collision;
}

glm::vec2 PedestrianController::safe_point() const {
  const float safe_limit = kRoadHalfWidth + kCurbMargin;
  const glm::vec2 current = flat_position();
  glm::vec2 best = route_.front();
  float best_distance = std::numeric_limits<float>::max();
  bool found = false;
  for (const glm::vec2& point : route_) {
    if (std::abs(point.x) < safe_limit) {
      continue;
    }
    const float distance = glm::length(point - current);
    if (distance < best_distance) {
      best_distance = distance;
      best = point;
      found = true;
    }
  }
  if (!found) {
    // Ruta entera dentro de la calzada: se retrocede al inicio.
    return route_.front();
  }
  return best;
}

}  // namespace liberty::game
