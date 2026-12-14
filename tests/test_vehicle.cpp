#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <cmath>

#include <glm/geometric.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/vehicle_config.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

constexpr float kStep = 1.0f / 60.0f;
constexpr float kPi = 3.14159265358979323846f;

glm::vec3 spawn_point(const liberty::game::VehicleConfig& config) {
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
  const liberty::game::VehicleInput idle{};
  for (int i = 0; i < 180; ++i) {
    vehicle.update(idle, kStep);
    world.step(kStep);
  }
}

glm::vec3 rear_axle(const liberty::game::VehicleController& vehicle,
                    float wheelbase) {
  const float heading = vehicle.heading();
  const glm::vec3 forward(std::sin(heading), 0.0f, std::cos(heading));
  return vehicle.position() - forward * (wheelbase * 0.5f);
}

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

TEST_CASE("vehiculo: se apoya sobre las cuatro ruedas", "[vehicle]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::VehicleController vehicle(world, config,
                                           spawn_point(config));
  settle(world, vehicle);

  const glm::vec3 pos = vehicle.position();
  REQUIRE(pos.y > 0.80f);
  REQUIRE(pos.y < 1.15f);
  for (int i = 0; i < 4; ++i) {
    REQUIRE(vehicle.wheel_contact(i));
  }
}

// Objetivo P2: 0-100 km/h en 8,5 s +- 0,5.
TEST_CASE("vehiculo: acelera hasta 100 km/h en 8,5 s", "[vehicle]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::VehicleController vehicle(world, config,
                                           spawn_point(config));
  settle(world, vehicle);

  liberty::game::VehicleInput input{};
  input.throttle = 1.0f;
  float elapsed = 0.0f;
  while (elapsed < 12.0f && vehicle.speed_kmh() < 100.0f) {
    vehicle.update(input, kStep);
    world.step(kStep);
    elapsed += kStep;
  }

  REQUIRE(vehicle.speed_kmh() >= 100.0f);
  REQUIRE(elapsed >= 8.0f);
  REQUIRE(elapsed <= 9.0f);
  REQUIRE(vehicle.gear() >= 2);
}

// Objetivo P2: frenada de 50 km/h a 0 en 12 m +- 1.
TEST_CASE("vehiculo: frena desde 50 km/h en 12 m", "[vehicle]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::VehicleController vehicle(world, config,
                                           spawn_point(config));
  settle(world, vehicle);

  liberty::game::VehicleInput throttle{};
  throttle.throttle = 1.0f;
  for (int step = 0; step < 1200 && vehicle.speed_kmh() < 50.0f; ++step) {
    vehicle.update(throttle, kStep);
    world.step(kStep);
  }
  REQUIRE(vehicle.speed_kmh() >= 50.0f);

  const float z_start = vehicle.position().z;
  liberty::game::VehicleInput brake{};
  brake.brake = 1.0f;
  float elapsed = 0.0f;
  while (elapsed < 10.0f && vehicle.speed_kmh() > 0.5f) {
    vehicle.update(brake, kStep);
    world.step(kStep);
    elapsed += kStep;
  }
  const float distance = vehicle.position().z - z_start;

  REQUIRE(distance >= 11.0f);
  REQUIRE(distance <= 13.0f);
}

// Objetivo P2: radio de giro estacionario dentro de +-5 % del modelo
// bicicleta cinemático R = batalla / tan(ángulo de dirección).
TEST_CASE("vehiculo: radio de giro sigue el modelo cinematico", "[vehicle]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::VehicleController vehicle(world, config,
                                           spawn_point(config));
  settle(world, vehicle);

  constexpr float kTargetSpeed = 0.5f;  // m/s, giro a paso de peatón
  world.set_linear_velocity(vehicle.body(), glm::vec3(0.0f, 0.0f, kTargetSpeed));

  liberty::game::VehicleInput input{};
  input.steer = 1.0f;

  double arc_length = 0.0;
  double turned = 0.0;
  float previous_heading = vehicle.heading();
  glm::vec3 previous_rear = rear_axle(vehicle, config.wheelbase);

  constexpr int kMeasureFrom = 240;  // 4 s para alcanzar el régimen
  constexpr int kTurnSteps = 420;
  for (int step = 0; step < kTurnSteps; ++step) {
    input.throttle = std::clamp(
        0.10f + (kTargetSpeed - vehicle.speed()) * 0.80f, 0.0f, 0.80f);
    vehicle.update(input, kStep);
    world.step(kStep);

    const glm::vec3 rear = rear_axle(vehicle, config.wheelbase);
    if (step >= kMeasureFrom) {
      arc_length += static_cast<double>(glm::length(rear - previous_rear));
      turned += static_cast<double>(
          wrap_angle(vehicle.heading() - previous_heading));
    }
    previous_rear = rear;
    previous_heading = vehicle.heading();
  }

  REQUIRE(std::abs(turned) > 0.05);
  const float measured =
      static_cast<float>(arc_length / std::abs(turned));
  const float model = config.wheelbase / std::tan(config.max_steer_angle);

  REQUIRE(std::abs(measured - model) <= 0.05f * model);
}

// Regresión: frenar en el aire no anula la velocidad horizontal.
TEST_CASE("vehiculo: el freno no detiene en seco un coche en el aire",
          "[vehicle]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;  // sin suelo: cae libre
  liberty::game::VehicleController vehicle(
      world, config, glm::vec3(0.0f, 50.0f, 0.0f));
  // Deriva lateral de 10 m/s con velocidad longitudinal nula.
  world.set_linear_velocity(vehicle.body(), glm::vec3(10.0f, 0.0f, 0.0f));

  liberty::game::VehicleInput input{};
  input.brake = 1.0f;
  for (int i = 0; i < 10; ++i) {
    vehicle.update(input, kStep);
    world.step(kStep);
  }
  const glm::vec3 velocity = world.linear_velocity(vehicle.body());
  REQUIRE(std::abs(velocity.x) > 9.5f);
}
