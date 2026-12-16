#include <catch2/catch_test_macros.hpp>

#include <cmath>

#include <glm/geometric.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/player_controller.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/game/vehicle_interaction.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

constexpr float kStep = 1.0f / 60.0f;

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

// Entrar solo es posible cerca de la puerta; al entrar la cápsula sale de la
// simulación y al salir vuelve justo al punto de la puerta, sobre el suelo.
TEST_CASE("interaccion: entrar y salir del vehiculo", "[interaction]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::VehicleController vehicle(world, config, spawn_point(config));
  settle(world, vehicle);

  // La puerta queda en el costado izquierdo del chasis; el jugador arranca a
  // su lado, apoyado en el suelo.
  liberty::game::PlayerController player(world, glm::vec3(-1.3f, 0.9f, 0.2f));
  const liberty::game::PlayerInput idle{};
  for (int i = 0; i < 60; ++i) {
    player.update(idle, kStep);
    world.step(kStep);
  }

  const std::uint64_t asserts_before = liberty::physics::jolt_assert_count();

  liberty::game::VehicleInteraction interaction(world, vehicle, player);
  REQUIRE(interaction.can_enter());
  REQUIRE(interaction.enter());
  REQUIRE(interaction.driving());

  // Con el jugador dentro, su cuerpo está fuera de la simulación: no se mueve.
  const glm::vec3 parked = player.position();
  for (int i = 0; i < 60; ++i) {
    world.step(kStep);
  }
  REQUIRE(glm::length(player.position() - parked) < 1.0e-4f);

  const glm::vec3 target = interaction.door_position();
  // La puerta queda fuera del chasis con hueco para la cápsula: el jugador no
  // aparece solapado con la carrocería al salir.
  REQUIRE(std::abs(target.x - vehicle.position().x) >=
          config.half_extents.x +
              liberty::game::PlayerController::kCapsuleRadius);
  REQUIRE(interaction.exit());
  REQUIRE(!interaction.driving());
  // Ya a pie, de nuevo junto a la puerta: puede volver a entrar.
  REQUIRE(interaction.can_enter());

  // Un paso para que Jolt asiente la cápsula en el punto exacto.
  player.update(idle, kStep);
  world.step(kStep);

  const glm::vec3 door = interaction.door_position();
  REQUIRE(glm::length(glm::vec2(player.position().x - door.x,
                                player.position().z - door.z)) < 0.02f);
  REQUIRE(std::abs(player.position().y - target.y) < 0.05f);

  // Entrar y salir del vehiculo no debe disparar ninguna aserción de Jolt.
  REQUIRE(liberty::physics::jolt_assert_count() == asserts_before);
}

// Lejos del coche no se puede entrar.
TEST_CASE("interaccion: no se entra desde lejos", "[interaction]") {
  liberty::game::VehicleConfig config;
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::VehicleController vehicle(world, config, spawn_point(config));
  settle(world, vehicle);

  liberty::game::PlayerController player(world, glm::vec3(10.0f, 0.9f, 10.0f));
  liberty::game::VehicleInteraction interaction(world, vehicle, player);

  REQUIRE_FALSE(interaction.can_enter());
  REQUIRE_FALSE(interaction.enter());
  REQUIRE_FALSE(interaction.driving());
}
