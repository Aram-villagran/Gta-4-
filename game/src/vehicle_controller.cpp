#include "liberty/game/vehicle_controller.hpp"

#include <algorithm>
#include <cmath>
#include <optional>

#include <glm/geometric.hpp>
#include <glm/gtc/quaternion.hpp>
#include <glm/vec3.hpp>

#include "liberty/core/profile.hpp"

namespace liberty::game {

namespace {

constexpr float kRaySlack = 0.12f;
// Referencia de velocidad para normalizar el deslizamiento. Sin ella, la
// rigidez del neumático cerca de velocidad cero crece sin límite y el paso
// explícito de 1/60 s se vuelve inestable (fuerzas alternantes y vuelco).
constexpr float kSlipReferenceSpeed = 3.0f;
// Denominador del ángulo de deriva lateral. A diferencia del longitudinal, el
// lateral sí puede usar la velocidad real: la relajación del neumático lo
// estabiliza, y así la geometría de giro a baja velocidad no se diluye.
constexpr float kLateralReferenceSpeed = 0.5f;
// Perturbación de deslizamiento para estimar dFx/dslip por diferencias finitas.
constexpr float kSlipProbe = 0.01f;
// Por debajo de esta velocidad angular el freno puede retener la rueda.
constexpr float kLockSpeed = 0.05f;
// Por debajo de esta velocidad longitudinal, con el freno pisado, se retiene
// el vehículo para que no quede reptando por el ciclo rueda-freno a 1/60 s.
constexpr float kBrakeHoldSpeed = 1.0f;
// Fracción de la adherencia disponible que puede usar el motor por rueda
// motriz. Sin este límite el par del motor supera al del neumático y la rueda
// patina sin control en cada paso (no hay inercia de transmisión modelada).
constexpr float kTractionControl = 0.85f;
// Constante de tiempo de relajación lateral del neumático [s]. Filtra el
// ángulo de deriva para que la rigidez lateral no excite el modo de 2 ciclos
// a 60 Hz.
constexpr float kLateralRelaxationTime = 0.06f;

float clampf(float value, float low, float high) {
  return std::max(low, std::min(value, high));
}

glm::vec3 wheel_position(const glm::quat& rotation, const glm::vec3& local) {
  return rotation * local;
}

/// Zona de daño a partir de un punto en el marco local del chasis. El morro
/// (z >= 1 m) se divide en motor si el impacto cae en la franja central; el
/// resto de la mitad trasera es "trasero" y los laterales, izquierda/derecha.
DamageZone damage_zone_for(const glm::vec3& local) {
  if (local.z >= 1.0f) {
    return std::abs(local.x) <= 0.45f ? DamageZone::engine
                                      : DamageZone::front;
  }
  if (local.z <= -1.0f) {
    return DamageZone::rear;
  }
  if (local.x >= 0.7f) {
    return DamageZone::right;
  }
  if (local.x <= -0.7f) {
    return DamageZone::left;
  }
  // Techo, bajos o zona central: el daño estructural se imputa al frontal.
  return DamageZone::front;
}

}  // namespace

VehicleController::VehicleController(physics::PhysicsWorld& world,
                                     const VehicleConfig& config,
                                     const glm::vec3& spawn, float yaw)
    : world_(&world),
      config_(config),
      body_(world.add_dynamic_box(config.half_extents, spawn, config.mass,
                                  glm::angleAxis(yaw, glm::vec3(0.0f, 1.0f,
                                                                0.0f)))),
      drivetrain_(config),
      tire_model_(config) {
  const float half_track = config_.track_width * 0.5f;
  const float half_wheelbase = config_.wheelbase * 0.5f;
  const float attach_y = -config_.half_extents.y;

  // Orden: delantera izquierda, delantera derecha, trasera izquierda,
  // trasera derecha. +Z es adelante y +X es derecha.
  wheels_[0].local_position =
      glm::vec3(-half_track, attach_y, half_wheelbase);
  wheels_[0].front = true;
  wheels_[0].driven = !config_.rear_wheel_drive;

  wheels_[1].local_position =
      glm::vec3(half_track, attach_y, half_wheelbase);
  wheels_[1].front = true;
  wheels_[1].driven = !config_.rear_wheel_drive;

  wheels_[2].local_position =
      glm::vec3(-half_track, attach_y, -half_wheelbase);
  wheels_[2].front = false;
  wheels_[2].driven = config_.rear_wheel_drive;

  wheels_[3].local_position =
      glm::vec3(half_track, attach_y, -half_wheelbase);
  wheels_[3].front = false;
  wheels_[3].driven = config_.rear_wheel_drive;
}

void VehicleController::update(const VehicleInput& input, float dt) {
  LIBERTY_ZONE_SCOPED("vehicle update");
  if (dt <= 0.0f) {
    return;
  }

  const glm::quat rotation = world_->rotation(body_);
  const glm::vec3 center = world_->position(body_);
  const glm::vec3 linear_velocity = world_->linear_velocity(body_);
  const glm::vec3 angular_velocity = world_->angular_velocity(body_);

  const glm::vec3 forward = rotation * glm::vec3(0.0f, 0.0f, 1.0f);
  const glm::vec3 right = rotation * glm::vec3(1.0f, 0.0f, 0.0f);
  const glm::vec3 up = rotation * glm::vec3(0.0f, 1.0f, 0.0f);
  const glm::vec3 down = -up;

  const float forward_speed = glm::dot(linear_velocity, forward);
  const float throttle = clampf(input.throttle, 0.0f, 1.0f);
  const float brake = clampf(input.brake, 0.0f, 1.0f);

  // Retener el coche solo si está apoyado (contacto del paso anterior) y casi
  // quieto en el plano: en el aire o derrapando de lado con poca velocidad
  // longitudinal, anular la velocidad horizontal sería un frenazo irreal.
  bool any_contact = false;
  for (const Wheel& wheel : wheels_) {
    any_contact = any_contact || wheel.contact;
  }
  const glm::vec3 planar_velocity =
      linear_velocity - up * glm::dot(linear_velocity, up);
  const bool brake_hold =
      brake > 0.0f && any_contact &&
      glm::length(planar_velocity) < kBrakeHoldSpeed;
  if (brake_hold) {
    for (Wheel& wheel : wheels_) {
      wheel.angular_speed = 0.0f;
    }
  }

  // El motor ve la velocidad de las ruedas motrices, no la del chasis: si
  // patinan, el régimen sube igualmente y el cambio/limitador reaccionan.
  float driven_wheel_speed = 0.0f;
  int driven_count = 0;
  for (const Wheel& wheel : wheels_) {
    if (wheel.driven) {
      driven_wheel_speed += wheel.angular_speed * config_.wheel_radius;
      ++driven_count;
    }
  }
  if (driven_count > 0) {
    driven_wheel_speed /= static_cast<float>(driven_count);
  } else {
    driven_wheel_speed = forward_speed;
  }

  const float total_drive_torque =
      drivetrain_.update(throttle, driven_wheel_speed, dt) *
      damage_.torque_scale();

  // El daño frontal recorta el ángulo máximo; el lateral descentra la
  // dirección hacia el lado dañado (pull), incluso con el volante centrado.
  const float steer_limit =
      config_.max_steer_angle * damage_.steer_scale();
  const float target_steer =
      clampf(clampf(input.steer, -1.0f, 1.0f) * steer_limit +
                 damage_.steer_pull(),
             -steer_limit, steer_limit);
  const float steer_step = config_.steer_rate * dt;
  steer_angle_ +=
      clampf(target_steer - steer_angle_, -steer_step, steer_step);

  // Geometría de Ackermann: en un giro cerrado la rueda interior recorre un
  // radio menor y debe girar más que la exterior. Con un ángulo común, en
  // radios pequeños (donde la vía ya no es despreciable frente al radio) las
  // dos ruedas quedan con deriva de signo opuesto: una satura y la otra
  // arrastra, y el vehículo subvira muy por encima del modelo cinemático.
  float steer_inner = 0.0f;
  float steer_outer = 0.0f;
  if (std::abs(steer_angle_) > 1.0e-4f) {
    constexpr float kHalfTrackFloor = 0.05f;
    const float turn_radius =
        config_.wheelbase / std::tan(std::abs(steer_angle_));
    steer_inner = std::atan(config_.wheelbase /
                            std::max(turn_radius - config_.track_width * 0.5f,
                                     kHalfTrackFloor));
    steer_outer = std::atan(
        config_.wheelbase / (turn_radius + config_.track_width * 0.5f));
  }

  int driven_wheels = 0;
  for (const Wheel& wheel : wheels_) {
    if (wheel.driven) {
      ++driven_wheels;
    }
  }

  const float ray_length = config_.suspension_rest_length +
                           config_.wheel_radius + kRaySlack;
  const float max_compression =
      config_.suspension_rest_length + config_.wheel_radius;
  const float wheel_radius = config_.wheel_radius;
  const float quarter_mass = std::max(config_.mass * 0.25f, 1.0f);

  for (std::size_t wheel_index = 0; wheel_index < wheels_.size();
       ++wheel_index) {
    Wheel& wheel = wheels_[wheel_index];
    const float grip_scale =
        damage_.wheel_grip_scale(static_cast<int>(wheel_index));
    const glm::vec3 attach =
        center + wheel_position(rotation, wheel.local_position);
    const std::optional<physics::RayHit> hit =
        world_->raycast(attach, down, ray_length, body_);

    wheel.contact = hit.has_value();
    wheel.compression = 0.0f;
    wheel.normal_load = 0.0f;
    wheel.slip_ratio = 0.0f;
    wheel.longitudinal_force = 0.0f;
    wheel.lateral_force = 0.0f;

    if (!wheel.contact) {
      wheel.angular_speed *= std::max(0.0f, 1.0f - 1.5f * dt);
      continue;
    }

    const float distance = hit->fraction * ray_length;
    wheel.compression =
        clampf(max_compression - distance, 0.0f, max_compression);
    const glm::vec3 contact_point = hit->point;
    // Las fuerzas se aplican en el anclaje de la suspensión sobre el chasis, no
    // en la huella del neumático: es donde la suspensión transmite la reacción.
    // Aplicarlas en el suelo añadía un brazo de balanceo grande y excitaba una
    // oscilación de dos ciclos en guiñada/lateral que reducía el agarre medio.
    const glm::vec3 force_point = attach;

    const glm::vec3 arm = contact_point - center;
    const glm::vec3 point_velocity =
        linear_velocity + glm::cross(angular_velocity, arm);
    const float compression_rate = glm::dot(point_velocity, down);
    const float suspension_force = std::max(
        config_.suspension_stiffness * wheel.compression +
            config_.suspension_damping * compression_rate,
        0.0f);
    wheel.normal_load = suspension_force;
    // La suspensión empuja a lo largo de la normal del suelo, no del eje
    // "arriba" del chasis. Aplicarla inclinada con el balanceo introducía una
    // componente lateral parásita que se sumaba al giro y falseaba el radio.
    world_->add_force_at(body_, hit->normal * suspension_force, force_point);

    float steer = 0.0f;
    if (wheel.front) {
      const bool left = wheel.local_position.x < 0.0f;
      // Positivo = giro a la derecha: la rueda derecha es la interior.
      const bool inner = (steer_angle_ > 0.0f) != left;
      steer = std::copysign(1.0f, steer_angle_) *
              (inner ? steer_inner : steer_outer);
    }
    const glm::quat steer_rotation = glm::angleAxis(steer, up);
    const glm::vec3 wheel_forward = steer_rotation * forward;
    const glm::vec3 wheel_right = steer_rotation * right;

    const float velocity_forward = glm::dot(point_velocity, wheel_forward);
    const float velocity_lateral = glm::dot(point_velocity, wheel_right);
    const float slip_denominator =
        std::max(std::abs(velocity_forward), kSlipReferenceSpeed);
    const float slip_ratio =
        (wheel.angular_speed * wheel_radius - velocity_forward) /
        slip_denominator;
    wheel.slip_ratio = slip_ratio;
    // Longitud de relajación del neumático: la deriva no responde de forma
    // instantánea. Sin este filtro, la rigidez lateral explícita queda en el
    // límite de estabilidad del paso de 1/60 s y el eje trasero oscila entre
    // tracción y deslizamiento en pasos alternos (chattering a Nyquist).
    const float relaxation = std::exp(-dt / kLateralRelaxationTime);
    wheel.filtered_lateral_velocity =
        relaxation * wheel.filtered_lateral_velocity +
        (1.0f - relaxation) * velocity_lateral;
    // El neumático se opone a la velocidad lateral del punto de contacto: si
    // el coche desliza hacia +X, la fuerza lateral debe apuntar a -X. Por eso
    // el ángulo de deriva lleva el signo contrario a velocity_lateral.
    const float lateral_denominator =
        std::max(std::abs(velocity_forward), kLateralReferenceSpeed);
    const float slip_angle =
        std::atan2(-wheel.filtered_lateral_velocity, lateral_denominator);

    const TireForce tire = tire_model_.evaluate(
        TireInput{slip_ratio, slip_angle, wheel.normal_load, grip_scale});
    wheel.lateral_force = tire.lateral;
    world_->add_force_at(body_, wheel_right * tire.lateral, force_point);

    // Pendiente dFx/dslip en el punto de operación, por diferencias finitas.
    const float probe_force =
        tire_model_
            .evaluate(TireInput{slip_ratio + kSlipProbe, slip_angle,
                                wheel.normal_load, grip_scale})
            .longitudinal;
    const float slip_stiffness =
        (probe_force - tire.longitudinal) / kSlipProbe;

    const float axle_bias = wheel.front ? config_.front_brake_bias
                                        : 1.0f - config_.front_brake_bias;
    const float brake_torque =
        brake * config_.max_brake_torque * axle_bias * 0.5f;
    const float rolling_torque =
        config_.rolling_resistance * wheel.normal_load * wheel_radius;
    const float resistance = brake_torque + rolling_torque;

    // Una rueda libre rueda sin deslizamiento: se fija su giro a la velocidad
    // de avance. Su dinámica propia es demasiado rígida para el paso fijo y no
    // aporta nada mientras no haya freno ni motor.
    if (!wheel.driven && brake_torque <= 0.0f) {
      wheel.angular_speed = velocity_forward / wheel_radius;
      wheel.slip_ratio = 0.0f;
      const float rolling_force =
          std::abs(velocity_forward) > 0.1f
              ? -std::copysign(config_.rolling_resistance *
                                   wheel.normal_load,
                               velocity_forward)
              : 0.0f;
      wheel.longitudinal_force = rolling_force;
      world_->add_force_at(body_, wheel_forward * rolling_force,
                           force_point);
      continue;
    }

    float drive_share = 0.0f;
    if (wheel.driven && driven_wheels > 0) {
      drive_share = total_drive_torque / static_cast<float>(driven_wheels);
      drive_share = std::min(
          drive_share, kTractionControl * config_.tire_friction *
                           wheel.normal_load * wheel_radius);
    }

    float wheel_torque = drive_share;
    const float free_net = drive_share - tire.longitudinal * wheel_radius;
    if (brake_torque > 0.0f && std::abs(wheel.angular_speed) <= kLockSpeed &&
        std::abs(free_net) <= resistance) {
      // El freno puede retener la rueda: queda bloqueada y el neumático
      // entrega la fuerza de frenada que corresponde a ese deslizamiento.
      wheel.angular_speed = 0.0f;
      wheel.slip_ratio = -velocity_forward / slip_denominator;
      // Una rueda bloqueada no pasa por el pico del neumático: desliza con un
      // coeficiente menor que el de adherencia. La fórmula mágica con un
      // deslizamiento de -1 daría casi cero, irreal para un neumático real.
      constexpr float kSlidingFriction = 0.85f;
      const float sliding_force = kSlidingFriction * grip_scale *
                                  config_.tire_friction * wheel.normal_load;
      const float locked_force =
          std::abs(velocity_forward) > 0.1f
              ? -std::copysign(sliding_force, velocity_forward)
              : 0.0f;
      wheel.longitudinal_force = locked_force;
      world_->add_force_at(body_, wheel_forward * locked_force,
                           force_point);
      continue;
    }
    if (std::abs(wheel.angular_speed) > kLockSpeed) {
      wheel_torque -= std::copysign(resistance, wheel.angular_speed);
    } else if (std::abs(free_net) > resistance) {
      wheel_torque -= std::copysign(resistance, free_net);
    }

    // Sistema lineal 2x2 (velocidad del chasis, giro de rueda) linealizado
    // alrededor del punto de operación. Conserva la inercia real de la rueda y
    // es estable con el paso fijo, a diferencia de integrar el giro explícito.
    const float stiffness = slip_stiffness / slip_denominator;
    const float a11 = quarter_mass / dt + stiffness;
    const float a12 = -stiffness * wheel_radius;
    const float a21 = -wheel_radius * stiffness;
    const float a22 = config_.wheel_inertia / dt +
                      wheel_radius * wheel_radius * stiffness;
    const float b1 = tire.longitudinal;
    const float b2 = wheel_torque - wheel_radius * tire.longitudinal;
    const float det = a11 * a22 - a12 * a21;

    float longitudinal_force = tire.longitudinal;
    if (std::abs(det) > 1.0e-6f) {
      const float delta_v = (b1 * a22 - a12 * b2) / det;
      const float delta_omega = (a11 * b2 - a21 * b1) / det;
      float omega_new = wheel.angular_speed + delta_omega;
      if (brake_torque > 0.0f && wheel.angular_speed * omega_new < 0.0f) {
        omega_new = 0.0f;
      }
      const float new_slip =
          (omega_new * wheel_radius - (velocity_forward + delta_v)) /
          slip_denominator;
      wheel.angular_speed = omega_new;
      wheel.slip_ratio = new_slip;
      longitudinal_force =
          tire_model_
              .evaluate(
                  TireInput{new_slip, slip_angle, wheel.normal_load, grip_scale})
              .longitudinal;
    }
    wheel.longitudinal_force = longitudinal_force;
    world_->add_force_at(body_, wheel_forward * longitudinal_force,
                         force_point);
  }

  if (brake_hold) {
    const glm::vec3 velocity = world_->linear_velocity(body_);
    world_->set_linear_velocity(body_, glm::vec3(0.0f, velocity.y, 0.0f));
  }
}

void VehicleController::handle_contact(const physics::ContactEvent& event) {
  // Se usan las transformadas que trae el evento: durante el aviso de contactos
  // el mundo está bloqueado y no se puede consultar el cuerpo.
  glm::vec3 point;
  glm::vec3 center;
  glm::quat rotation;
  if (event.first.value == body_.value) {
    point = event.point_on_first;
    center = event.position_first;
    rotation = event.rotation_first;
  } else if (event.second.value == body_.value) {
    point = event.point_on_second;
    center = event.position_second;
    rotation = event.rotation_second;
  } else {
    return;
  }

  const glm::vec3 local = glm::inverse(rotation) * (point - center);
  damage_.add_impact(damage_zone_for(local), event.closing_speed);
}

void VehicleController::apply_impact(DamageZone zone, float closing_speed) {
  damage_.add_impact(zone, closing_speed);
}

const VehicleDamage& VehicleController::damage() const { return damage_; }

const VehicleConfig& VehicleController::config() const { return config_; }

glm::vec3 VehicleController::position() const {
  return world_->position(body_);
}

glm::vec3 VehicleController::velocity() const {
  return world_->linear_velocity(body_);
}

float VehicleController::speed() const {
  const glm::quat rotation = world_->rotation(body_);
  const glm::vec3 forward = rotation * glm::vec3(0.0f, 0.0f, 1.0f);
  return glm::dot(world_->linear_velocity(body_), forward);
}

float VehicleController::speed_kmh() const { return speed() * 3.6f; }

float VehicleController::steer_angle() const { return steer_angle_; }

float VehicleController::heading() const {
  const glm::vec3 forward =
      world_->rotation(body_) * glm::vec3(0.0f, 0.0f, 1.0f);
  return std::atan2(forward.x, forward.z);
}

int VehicleController::gear() const { return drivetrain_.gear(); }

float VehicleController::rpm() const { return drivetrain_.rpm(); }

bool VehicleController::wheel_contact(int index) const {
  if (index < 0 || index >= static_cast<int>(wheels_.size())) {
    return false;
  }
  return wheels_[static_cast<std::size_t>(index)].contact;
}

float VehicleController::wheel_normal_load(int index) const {
  if (index < 0 || index >= static_cast<int>(wheels_.size())) {
    return 0.0f;
  }
  return wheels_[static_cast<std::size_t>(index)].normal_load;
}

float VehicleController::wheel_slip_ratio(int index) const {
  if (index < 0 || index >= static_cast<int>(wheels_.size())) {
    return 0.0f;
  }
  return wheels_[static_cast<std::size_t>(index)].slip_ratio;
}

float VehicleController::wheel_longitudinal_force(int index) const {
  if (index < 0 || index >= static_cast<int>(wheels_.size())) {
    return 0.0f;
  }
  return wheels_[static_cast<std::size_t>(index)].longitudinal_force;
}

float VehicleController::wheel_lateral_force(int index) const {
  if (index < 0 || index >= static_cast<int>(wheels_.size())) {
    return 0.0f;
  }
  return wheels_[static_cast<std::size_t>(index)].lateral_force;
}

physics::BodyId VehicleController::body() const { return body_; }

}  // namespace liberty::game
