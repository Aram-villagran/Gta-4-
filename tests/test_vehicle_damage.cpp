#include <catch2/catch_test_macros.hpp>

#include <cmath>

#include <glm/vec3.hpp>

#include "liberty/game/vehicle_config.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/game/vehicle_damage.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

using liberty::game::DamageZone;
using liberty::game::VehicleConfig;
using liberty::game::VehicleDamage;
using liberty::game::VehicleInput;

constexpr float kStep = 1.0f / 60.0f;

glm::vec3 spawn_point(const VehicleConfig& config) {
  return glm::vec3(0.0f, config.wheel_radius + config.suspension_rest_length +
                              config.half_extents.y,
                   0.0f);
}

void add_ground(liberty::physics::PhysicsWorld& world) {
  world.add_static_box(glm::vec3(500.0f, 0.5f, 500.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

void settle(liberty::physics::PhysicsWorld& world,
            liberty::game::VehicleController& vehicle) {
  const VehicleInput idle{};
  for (int i = 0; i < 180; ++i) {
    vehicle.update(idle, kStep);
    world.step(kStep);
  }
}

}  // namespace

// Por debajo del umbral el roce no deja daño; dos impactos a la velocidad de
// referencia saturan la zona.
TEST_CASE("danio: umbral y saturacion por zona", "[damage]") {
  VehicleDamage damage;

  damage.add_impact(DamageZone::front, VehicleDamage::kImpactThreshold - 0.5f);
  REQUIRE(damage.zone(DamageZone::front) == 0.0f);

  damage.add_impact(DamageZone::front, VehicleDamage::kFullImpactSpeed);
  REQUIRE(damage.zone(DamageZone::front) ==
          VehicleDamage::kDamagePerFullImpact);

  damage.add_impact(DamageZone::front, VehicleDamage::kFullImpactSpeed);
  REQUIRE(damage.zone(DamageZone::front) == 1.0f);

  // Un tercer impacto no puede pasar de uno.
  damage.add_impact(DamageZone::front, VehicleDamage::kFullImpactSpeed);
  REQUIRE(damage.zone(DamageZone::front) == 1.0f);

  // Las demás zonas siguen intactas.
  REQUIRE(damage.zone(DamageZone::rear) == 0.0f);
  REQUIRE(damage.zone(DamageZone::left) == 0.0f);
  REQUIRE(damage.zone(DamageZone::right) == 0.0f);
  REQUIRE(damage.zone(DamageZone::engine) == 0.0f);
}

// Los efectos son monótonos: el daño solo quita par, ángulo y adherencia.
TEST_CASE("danio: efectos sobre par, direccion y adherencia", "[damage]") {
  VehicleDamage damage;
  REQUIRE(damage.torque_scale() == 1.0f);
  REQUIRE(damage.steer_scale() == 1.0f);
  REQUIRE(damage.steer_pull() == 0.0f);
  for (int wheel = 0; wheel < 4; ++wheel) {
    REQUIRE(damage.wheel_grip_scale(wheel) == 1.0f);
  }

  damage.add_impact(DamageZone::engine, VehicleDamage::kFullImpactSpeed);
  damage.add_impact(DamageZone::engine, VehicleDamage::kFullImpactSpeed);
  damage.add_impact(DamageZone::front, VehicleDamage::kFullImpactSpeed);
  damage.add_impact(DamageZone::front, VehicleDamage::kFullImpactSpeed);
  damage.add_impact(DamageZone::right, VehicleDamage::kFullImpactSpeed);
  damage.add_impact(DamageZone::right, VehicleDamage::kFullImpactSpeed);

  REQUIRE(damage.torque_scale() <= 0.30f);
  REQUIRE(damage.steer_scale() <= 0.45f);
  REQUIRE(damage.steer_pull() > 0.0f);

  // Las dos ruedas del lado derecho (1 y 3) pierden adherencia; las izquierdas
  // pierden solo lo que aporta el eje delantero.
  REQUIRE(damage.wheel_grip_scale(1) < damage.wheel_grip_scale(0));
  REQUIRE(damage.wheel_grip_scale(3) < damage.wheel_grip_scale(2));
  for (int wheel = 0; wheel < 4; ++wheel) {
    REQUIRE(damage.wheel_grip_scale(wheel) >=
            VehicleDamage::kMinGripScale - 1.0e-6f);
  }

  damage.clear();
  REQUIRE(damage.total() == 0.0f);
}

// El punto de contacto se traduce al marco local y elige la zona correcta.
TEST_CASE("danio: el contacto elige la zona por posicion local", "[damage]") {
  VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);
  liberty::game::VehicleController vehicle(world, config, spawn_point(config));
  settle(world, vehicle);

  const glm::vec3 center = vehicle.position();
  auto impact_at = [&](const glm::vec3& local) {
    liberty::physics::ContactEvent event{};
    event.first = vehicle.body();
    event.position_first = center;
    event.rotation_first = world.rotation(vehicle.body());
    event.point_on_first = center + local;
    event.point_on_second = event.point_on_first;
    event.closing_speed = VehicleDamage::kFullImpactSpeed;
    // Dos golpes por zona para saturarla.
    vehicle.handle_contact(event);
    vehicle.handle_contact(event);
  };

  impact_at(glm::vec3(0.0f, 0.0f, 1.6f));   // morro centrado -> motor
  impact_at(glm::vec3(0.8f, 0.0f, 1.6f));   // morro lateral -> frontal
  impact_at(glm::vec3(0.0f, 0.0f, -1.6f));  // cola -> trasera
  impact_at(glm::vec3(-0.95f, 0.0f, 0.0f)); // costado izquierdo

  const VehicleDamage& damage = vehicle.damage();
  REQUIRE(damage.zone(DamageZone::engine) == 1.0f);
  REQUIRE(damage.zone(DamageZone::front) == 1.0f);
  REQUIRE(damage.zone(DamageZone::rear) == 1.0f);
  REQUIRE(damage.zone(DamageZone::left) == 1.0f);
  REQUIRE(damage.zone(DamageZone::right) == 0.0f);
}

// El par del motor danado se traduce en menos aceleración real.
TEST_CASE("danio: el motor danado acelera menos", "[damage][vehicle]") {
  VehicleConfig config;

  auto speed_after_four_seconds = [&](bool damaged) {
    liberty::physics::PhysicsWorld world;
    add_ground(world);
    liberty::game::VehicleController vehicle(world, config,
                                             spawn_point(config));
    settle(world, vehicle);
    if (damaged) {
      vehicle.apply_impact(DamageZone::engine,
                           VehicleDamage::kFullImpactSpeed);
      vehicle.apply_impact(DamageZone::engine,
                           VehicleDamage::kFullImpactSpeed);
    }
    VehicleInput input{};
    input.throttle = 1.0f;
    for (int i = 0; i < 240; ++i) {
      vehicle.update(input, kStep);
      world.step(kStep);
    }
    return vehicle.speed();
  };

  const float healthy = speed_after_four_seconds(false);
  const float damaged = speed_after_four_seconds(true);
  REQUIRE(healthy > 10.0f);
  REQUIRE(damaged < healthy * 0.75f);
}

// Un daño lateral tira de la dirección hacia ese lado incluso sin entrada.
TEST_CASE("danio: el lado danado desvia la direccion", "[damage][vehicle]") {
  VehicleConfig config;

  auto steer_after_impact = [&](DamageZone zone) {
    liberty::physics::PhysicsWorld world;
    add_ground(world);
    liberty::game::VehicleController vehicle(world, config,
                                             spawn_point(config));
    settle(world, vehicle);
    vehicle.apply_impact(zone, VehicleDamage::kFullImpactSpeed);
    const VehicleInput idle{};
    for (int i = 0; i < 30; ++i) {
      vehicle.update(idle, kStep);
      world.step(kStep);
    }
    return vehicle.steer_angle();
  };

  const float to_the_right = steer_after_impact(DamageZone::right);
  const float to_the_left = steer_after_impact(DamageZone::left);
  REQUIRE(to_the_right > 0.01f);
  REQUIRE(to_the_left < -0.01f);
}
