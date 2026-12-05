#include <catch2/catch_test_macros.hpp>

#include <cmath>

#include <glm/geometric.hpp>
#include <glm/gtc/quaternion.hpp>
#include <glm/trigonometric.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/chase_camera.hpp"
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

}  // namespace

// Con el coche mirando a +Z, la cámara arranca detrás (z negativo), a la
// distancia pedida, y la guiñada es la del vehículo más pi.
TEST_CASE("camara: arranca detras del vehiculo", "[camera]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::VehicleController vehicle(world, config, spawn_point(config));
  settle(world, vehicle);

  liberty::game::ChaseCamera camera(world, vehicle, 6.5f, 1.10f, 0.22f);
  camera.update(0.0f);

  const liberty::game::CameraPose pose = camera.pose();
  REQUIRE(pose.position.z < vehicle.position().z);
  REQUIRE(pose.position.y > vehicle.position().y);
  REQUIRE(std::abs(camera.distance() - 6.5f) < 0.5f);
  REQUIRE(std::abs(camera.yaw() - kPi) < 0.01f);
}

// Si hay una pared detrás, la cámara se acerca: nunca atraviesa geometría.
TEST_CASE("camara: la pared detras acerca la camara", "[camera]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);
  // Pared a tres metros por detrás del coche, lo bastante alta para tapar la
  // línea de la cámara.
  world.add_static_box(glm::vec3(4.0f, 3.0f, 0.25f),
                       glm::vec3(0.0f, 3.0f, -3.0f));

  liberty::game::VehicleController vehicle(world, config, spawn_point(config));
  settle(world, vehicle);

  liberty::game::ChaseCamera camera(world, vehicle, 6.5f, 1.10f, 0.22f);
  camera.update(0.0f);   // fija la orientación
  camera.update(kStep);  // ya sondea la colisión

  REQUIRE(camera.distance() < 5.0f);
  // Y la cámara queda delante de la pared (z > -3), no dentro de ella.
  REQUIRE(camera.pose().position.z > -3.0f);
}

// La guiñada acompaña al coche con retardo, no de golpe.
TEST_CASE("camara: la guinada sigue al vehiculo con retardo", "[camera]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::VehicleController vehicle(world, config, spawn_point(config));
  settle(world, vehicle);

  liberty::game::ChaseCamera camera(world, vehicle, 6.5f, 1.10f, 0.22f);
  camera.update(0.0f);
  REQUIRE(std::abs(camera.yaw() - kPi) < 0.01f);

  // Girar el chasis 90 grados: la cámara no debe copiarlo en un solo paso.
  world.set_transform(vehicle.body(), vehicle.position(),
                      glm::angleAxis(kPi * 0.5f, glm::vec3(0.0f, 1.0f, 0.0f)));
  camera.update(kStep);
  const float moved = std::abs(camera.yaw() - kPi);
  REQUIRE(moved > 0.0f);
  REQUIRE(moved < kPi * 0.5f);

  // Tras un segundo, ya casi alineada.
  for (int i = 0; i < 60; ++i) {
    camera.update(kStep);
  }
  REQUIRE(std::abs(camera.yaw() - (kPi * 1.5f)) < 0.15f);
}
