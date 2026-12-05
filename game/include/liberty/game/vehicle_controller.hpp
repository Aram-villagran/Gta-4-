#pragma once

#include <array>

#include <glm/vec3.hpp>

#include "liberty/game/drivetrain.hpp"
#include "liberty/game/tire_model.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/game/vehicle_damage.hpp"
#include "liberty/physics/physics_world.hpp"

namespace liberty::game {

struct VehicleInput {
  float throttle = 0.0f;  // [0,1]
  float brake = 0.0f;     // [0,1]
  float steer = 0.0f;     // [-1,1], positivo = derecha
};

/// Vehículo de cuerpo rígido único con cuatro raycasts de rueda.
///
/// El llamante debe invocar `update` y después `world.step(dt)` una vez por
/// paso fijo. `spawn` es el centro del chasis; para dejarlo apoyado sobre suelo
/// plano, usa `wheel_radius + suspension_rest_length + half_extents.y`.
class VehicleController {
 public:
  VehicleController(physics::PhysicsWorld& world, const VehicleConfig& config,
                    const glm::vec3& spawn, float yaw = 0.0f);

  void update(const VehicleInput& input, float dt);

  /// Aplica un contacto nuevo. Si el vehículo participa, traduce el punto al
  /// marco local, deduce la zona e incorpora el daño. Es seguro llamarlo desde
  /// el callback de contactos de `PhysicsWorld`.
  void handle_contact(const physics::ContactEvent& event);
  /// Atajo para pruebas y herramientas: daño directo a una zona.
  void apply_impact(DamageZone zone, float closing_speed);
  [[nodiscard]] const VehicleDamage& damage() const;

  [[nodiscard]] const VehicleConfig& config() const;
  [[nodiscard]] glm::vec3 position() const;
  [[nodiscard]] glm::vec3 velocity() const;
  [[nodiscard]] float speed() const;      // m/s, positivo hacia delante
  [[nodiscard]] float speed_kmh() const;  // km/h
  [[nodiscard]] float heading() const;    // rad, giro alrededor de +Y
  [[nodiscard]] float steer_angle() const;  // rad, ruedas delanteras
  [[nodiscard]] int gear() const;
  [[nodiscard]] float rpm() const;
  [[nodiscard]] bool wheel_contact(int index) const;
  [[nodiscard]] float wheel_normal_load(int index) const;
  [[nodiscard]] float wheel_slip_ratio(int index) const;
  [[nodiscard]] float wheel_longitudinal_force(int index) const;
  [[nodiscard]] float wheel_lateral_force(int index) const;
  [[nodiscard]] physics::BodyId body() const;

 private:
  struct Wheel {
    glm::vec3 local_position{0.0f};
    float angular_speed = 0.0f;
    float compression = 0.0f;
    float normal_load = 0.0f;
    float slip_ratio = 0.0f;
    float longitudinal_force = 0.0f;
    float lateral_force = 0.0f;
    float filtered_lateral_velocity = 0.0f;
    bool front = false;
    bool driven = false;
    bool contact = false;
  };

  physics::PhysicsWorld* world_;
  VehicleConfig config_;
  physics::BodyId body_;
  Drivetrain drivetrain_;
  TireModel tire_model_;
  VehicleDamage damage_;
  std::array<Wheel, 4> wheels_{};
  float steer_angle_ = 0.0f;
};

}  // namespace liberty::game
