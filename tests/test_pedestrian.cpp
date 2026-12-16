#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <cmath>
#include <limits>
#include <vector>

#include <glm/geometric.hpp>
#include <glm/gtc/quaternion.hpp>
#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/pedestrian.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

using liberty::game::PedestrianController;
using liberty::game::VehicleConfig;
using liberty::game::VehicleController;

constexpr float kStep = 1.0f / 60.0f;

glm::vec3 car_spawn(const VehicleConfig& config, float z) {
  return glm::vec3(2.2f, config.wheel_radius + config.suspension_rest_length +
                              config.half_extents.y,
                   z);
}

/// Solapamiento en el plano XZ entre la caja del coche y la cápsula del peatón.
bool overlaps(const VehicleConfig& config, const glm::vec3& car_center,
              const glm::quat& car_rotation, const glm::vec3& ped_center) {
  const glm::vec3 local = glm::inverse(car_rotation) * (ped_center - car_center);
  return std::abs(local.x) <
             config.half_extents.x + PedestrianController::kCapsuleRadius &&
         std::abs(local.z) <
             config.half_extents.z + PedestrianController::kCapsuleRadius;
}

struct SeedResult {
  bool collision = false;
  bool crossed = false;
  float min_gap = std::numeric_limits<float>::max();
};

/// Un coche que circula por el carril derecho y un peatón que cruza en
/// ping-pong en z = 6. El peatón debe ceder el paso y cruzar después del coche.
SeedResult run_seed(int seed) {
  const VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  world.add_static_box(glm::vec3(200.0f, 0.5f, 200.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));

  const float speed_kmh = 15.0f + 55.0f * static_cast<float>(seed % 100) / 99.0f;
  const float start_z = -20.0f - static_cast<float>(seed % 5);
  VehicleController car(world, config, car_spawn(config, start_z));
  world.set_linear_velocity(car.body(),
                            glm::vec3(0.0f, 0.0f, speed_kmh / 3.6f));
  PedestrianController ped(
      world, std::vector<glm::vec2>{{-5.4f, 6.0f}, {5.4f, 6.0f}});

  SeedResult result;
  const liberty::game::VehicleInput idle{};
  for (int step = 0; step < 1800; ++step) {
    ped.update(car, kStep);
    car.update(idle, kStep);
    world.step(kStep);

    const glm::vec3 car_center = car.position();
    const glm::vec3 ped_center = ped.position();
    if (overlaps(config, car_center, world.rotation(car.body()), ped_center)) {
      result.collision = true;
    }
    result.min_gap =
        std::min(result.min_gap, glm::length(ped_center - car_center));
    if (car_center.z > 6.0f && ped_center.x > 4.5f) {
      result.crossed = true;
    }
    if (result.crossed && car_center.z > 25.0f) {
      break;
    }
  }
  return result;
}

}  // namespace

// S-04 de TESTING: el peatón que cruza no es atropellado y termina cruzando.
TEST_CASE("peaton: evita el coche en 100 semillas", "[pedestrian]") {
  int successes = 0;
  for (int seed = 0; seed < 100; ++seed) {
    const SeedResult result = run_seed(seed);
    if (!result.collision && result.crossed) {
      ++successes;
    }
  }
  // Sin margen: las 100 semillas deben cruzar sin que la caja del coche toque
  // la cápsula del peatón (antes bastaba con 95/100 y un hueco de centro).
  REQUIRE(successes == 100);
}

// Regresión: una ruta vacía no debe desreferenciar `front()` al construir el
// cuerpo; el controlador queda inerte en el origen.
TEST_CASE("peaton: ruta vacia no rompe el controlador", "[pedestrian]") {
  const VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  world.add_static_box(glm::vec3(200.0f, 0.5f, 200.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
  VehicleController car(world, config, car_spawn(config, -6.0f));
  PedestrianController ped(world, std::vector<glm::vec2>{});
  const liberty::game::VehicleInput idle{};

  for (int step = 0; step < 60; ++step) {
    ped.update(car, kStep);
    car.update(idle, kStep);
    world.step(kStep);
  }
  REQUIRE_FALSE(ped.yielding());
  REQUIRE(std::abs(ped.position().x) < 1.0f);
  REQUIRE(std::abs(ped.position().z) < 1.0f);
}

TEST_CASE("peaton: cede al coche que se acerca y reanuda al pasar",
          "[pedestrian]") {
  const VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  world.add_static_box(glm::vec3(200.0f, 0.5f, 200.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));

  // Coche parado a 12 m del cruce, mirando al peatón: no hay amenaza.
  VehicleController car(world, config, car_spawn(config, -6.0f));
  PedestrianController ped(
      world, std::vector<glm::vec2>{{-5.4f, 6.0f}, {5.4f, 6.0f}});
  const liberty::game::VehicleInput idle{};

  for (int step = 0; step < 180; ++step) {
    ped.update(car, kStep);
    car.update(idle, kStep);
    world.step(kStep);
  }
  REQUIRE_FALSE(ped.yielding());
  const float forward_before = ped.position().x;

  // El coche se lanza hacia el cruce: el peatón debe retroceder a la acera.
  world.set_linear_velocity(car.body(), glm::vec3(0.0f, 0.0f, 12.0f));
  bool yielded = false;
  float min_x = ped.position().x;
  for (int step = 0; step < 240 && car.position().z < 8.0f; ++step) {
    ped.update(car, kStep);
    car.update(idle, kStep);
    world.step(kStep);
    yielded = yielded || ped.yielding();
    min_x = std::min(min_x, ped.position().x);
  }
  REQUIRE(yielded);
  REQUIRE(min_x < forward_before - 0.2f);
}
