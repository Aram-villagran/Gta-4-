#include <catch2/catch_test_macros.hpp>

#include <cmath>

#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/player_controller.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

constexpr float kStep = 1.0f / 60.0f;

void add_floor(liberty::physics::PhysicsWorld& world) {
  world.add_static_box(glm::vec3(10.0f, 0.5f, 10.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

}  // namespace

// El jugador debe caer desde el spawn y quedar de pie sobre el suelo.
TEST_CASE("jugador: cae y aterriza sobre el suelo", "[player]") {
  liberty::physics::PhysicsWorld world;
  add_floor(world);

  liberty::game::PlayerController player(world, glm::vec3(0.0f, 2.0f, 0.0f));
  const liberty::game::PlayerInput idle{};

  for (int i = 0; i < 180; ++i) {
    player.update(idle, kStep);
    world.step(kStep);
  }

  const glm::vec3 pos = player.position();
  const bool is_grounded = player.grounded();
  REQUIRE(std::abs(pos.y - 0.9f) < 0.1f);
  REQUIRE(is_grounded);
}

// Con entrada hacia adelante el jugador debe desplazarse por +Z.
TEST_CASE("jugador: avanza con la entrada", "[player]") {
  liberty::physics::PhysicsWorld world;
  add_floor(world);

  liberty::game::PlayerController player(world, glm::vec3(0.0f, 0.9f, 0.0f));
  const liberty::game::PlayerInput idle{};

  for (int i = 0; i < 30; ++i) {
    player.update(idle, kStep);
    world.step(kStep);
  }

  liberty::game::PlayerInput forward{};
  forward.move = glm::vec2(0.0f, 1.0f);

  for (int i = 0; i < 60; ++i) {
    player.update(forward, kStep);
    world.step(kStep);
  }

  const glm::vec3 pos = player.position();
  REQUIRE(pos.z > 3.0f);
}

// El salto debe elevar al jugador por encima de 1.2 m y devolverlo al suelo.
TEST_CASE("jugador: salta y vuelve al suelo", "[player]") {
  liberty::physics::PhysicsWorld world;
  add_floor(world);

  liberty::game::PlayerController player(world, glm::vec3(0.0f, 0.9f, 0.0f));
  const liberty::game::PlayerInput idle{};

  for (int i = 0; i < 30; ++i) {
    player.update(idle, kStep);
    world.step(kStep);
  }

  liberty::game::PlayerInput jump{};
  jump.jump = true;
  player.update(jump, kStep);
  world.step(kStep);

  float max_y = player.position().y;
  for (int i = 0; i < 120; ++i) {
    player.update(idle, kStep);
    world.step(kStep);
    const float y = player.position().y;
    if (y > max_y) {
      max_y = y;
    }
  }

  const glm::vec3 pos = player.position();
  const bool is_grounded = player.grounded();
  REQUIRE(max_y > 1.2f);
  REQUIRE(is_grounded);
  REQUIRE(std::abs(pos.y - 0.9f) < 0.15f);
}
