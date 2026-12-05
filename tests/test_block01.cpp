#include <catch2/catch_test_macros.hpp>

#include <cmath>

#include <glm/geometric.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/block01.hpp"

namespace {

using liberty::game::Block01;
using liberty::game::CameraPose;
using liberty::game::PlayerInput;
using liberty::game::VehicleInput;

constexpr float kStep = 1.0f / 60.0f;

void settle(Block01& block, int steps) {
  for (int i = 0; i < steps; ++i) {
    block.update(PlayerInput{}, VehicleInput{}, false, kStep);
  }
}

}  // namespace

// S-05 de TESTING: recorrido completo de la manzana a pie y en coche.
TEST_CASE("block01: entrar, conducir y salir", "[block01]") {
  Block01 block;
  settle(block, 60);

  REQUIRE_FALSE(block.driving());
  REQUIRE(block.interaction().can_enter());

  block.update(PlayerInput{}, VehicleInput{}, true, kStep);
  REQUIRE(block.driving());

  const glm::vec3 start = block.vehicle().position();
  VehicleInput throttle{};
  throttle.throttle = 1.0f;
  for (int i = 0; i < 120; ++i) {
    block.update(PlayerInput{}, throttle, false, kStep);
  }
  REQUIRE(glm::length(block.vehicle().position() - start) > 5.0f);

  // La cámara de persecución va detrás del coche.
  const CameraPose chase = block.camera_pose();
  const float heading = block.vehicle().heading();
  const glm::vec3 forward(std::sin(heading), 0.0f, std::cos(heading));
  const glm::vec3 behind = chase.position - block.vehicle().position();
  REQUIRE(glm::dot(glm::vec3(behind.x, 0.0f, behind.z), forward) < 0.0f);

  VehicleInput brake{};
  brake.brake = 1.0f;
  for (int i = 0; i < 600 && block.vehicle().speed_kmh() > 1.0f; ++i) {
    block.update(PlayerInput{}, brake, false, kStep);
  }
  REQUIRE(block.vehicle().speed_kmh() <= 1.0f);

  block.update(PlayerInput{}, VehicleInput{}, true, kStep);
  REQUIRE_FALSE(block.driving());

  const glm::vec3 door = block.interaction().door_position();
  const glm::vec3 player = block.player().position();
  REQUIRE(std::abs(player.x - door.x) < 0.02f);
  REQUIRE(std::abs(player.z - door.z) < 0.02f);
}

namespace {

struct Snapshot {
  glm::vec3 car{0.0f};
  float heading = 0.0f;
  float speed = 0.0f;
  glm::vec3 player{0.0f};
  glm::vec3 crossing{0.0f};
  glm::vec3 sidewalk{0.0f};
  glm::vec3 camera{0.0f};
};

bool same(const Snapshot& a, const Snapshot& b) {
  return glm::all(glm::equal(a.car, b.car)) && a.heading == b.heading &&
         a.speed == b.speed && glm::all(glm::equal(a.player, b.player)) &&
         glm::all(glm::equal(a.crossing, b.crossing)) &&
         glm::all(glm::equal(a.sidewalk, b.sidewalk)) &&
         glm::all(glm::equal(a.camera, b.camera));
}

/// Camina, entra, acelera, frena y sale; devuelve el estado final.
Snapshot scripted_run() {
  Block01 block;
  PlayerInput walk{};
  walk.move = glm::vec2(0.4f, 0.0f);
  for (int i = 0; i < 30; ++i) {
    block.update(walk, VehicleInput{}, false, kStep);
  }
  block.update(walk, VehicleInput{}, true, kStep);

  VehicleInput throttle{};
  throttle.throttle = 0.8f;
  throttle.steer = 0.2f;
  for (int i = 0; i < 90; ++i) {
    block.update(walk, throttle, false, kStep);
  }
  VehicleInput brake{};
  brake.brake = 1.0f;
  for (int i = 0; i < 90; ++i) {
    block.update(walk, brake, false, kStep);
  }
  block.update(walk, VehicleInput{}, true, kStep);
  for (int i = 0; i < 30; ++i) {
    block.update(walk, VehicleInput{}, false, kStep);
  }

  const CameraPose pose = block.camera_pose();
  Snapshot snapshot;
  snapshot.car = block.vehicle().position();
  snapshot.heading = block.vehicle().heading();
  snapshot.speed = block.vehicle().speed();
  snapshot.player = block.player().position();
  snapshot.crossing = block.crossing_pedestrian().position();
  snapshot.sidewalk = block.sidewalk_pedestrian().position();
  snapshot.camera = pose.position;
  return snapshot;
}

}  // namespace

TEST_CASE("block01: la manzana es reproducible paso a paso", "[block01]") {
  const Snapshot first = scripted_run();
  const Snapshot second = scripted_run();
  REQUIRE(same(first, second));
}
