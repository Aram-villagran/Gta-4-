#include <catch2/catch_test_macros.hpp>

#include <cmath>

#include <glm/geometric.hpp>
#include <glm/trigonometric.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/follow_camera.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

constexpr int kNoObstacleSteps = 180;
constexpr int kObstacleSteps = 120;
constexpr float kStep = 1.0f / 60.0f;
constexpr float kDesiredDistance = 5.0f;

glm::vec3 direction_from(float yaw, float pitch) {
  const float cos_pitch = std::cos(pitch);
  return glm::vec3(std::sin(yaw) * cos_pitch, std::sin(pitch),
                   std::cos(yaw) * cos_pitch);
}

void add_ground(liberty::physics::PhysicsWorld& world) {
  world.add_static_box(glm::vec3(10.0f, 0.5f, 10.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

}  // namespace

TEST_CASE("camara: sin obstaculo mantiene la distancia", "[camera]") {
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::FollowCamera camera(world);
  const glm::vec3 target(0.0f, 1.5f, 0.0f);
  const float yaw = 0.0f;
  const float pitch = 0.3f;

  for (int i = 0; i < kNoObstacleSteps; ++i) {
    camera.update(target, yaw, pitch, kStep);
  }

  const float distance = camera.distance();
  REQUIRE(std::abs(distance - kDesiredDistance) < 0.05f);

  const liberty::game::CameraPose pose = camera.pose();
  const glm::vec3 expected =
      target + direction_from(yaw, pitch) * kDesiredDistance;
  REQUIRE(glm::length(pose.position - expected) < 0.05f);
}

TEST_CASE("camara: una pared reduce la distancia", "[camera]") {
  liberty::physics::PhysicsWorld world;
  add_ground(world);
  world.add_static_box(glm::vec3(2.0f, 2.0f, 0.05f),
                       glm::vec3(0.0f, 1.5f, 2.0f));

  liberty::game::FollowCamera camera(world);
  const glm::vec3 target(0.0f, 1.5f, 0.0f);

  for (int i = 0; i < kObstacleSteps; ++i) {
    camera.update(target, 0.0f, 0.0f, kStep);
  }

  const float distance = camera.distance();
  REQUIRE(distance >= 1.0f);
  REQUIRE(distance <= 1.75f);

  const liberty::game::CameraPose pose = camera.pose();
  REQUIRE(pose.position.z < 1.95f);
}

TEST_CASE("camara: no atraviesa el suelo", "[camera]") {
  liberty::physics::PhysicsWorld world;
  add_ground(world);

  liberty::game::FollowCamera camera(world);
  const glm::vec3 target(0.0f, 1.5f, 0.0f);

  for (int i = 0; i < kObstacleSteps; ++i) {
    camera.update(target, 0.0f, -0.6f, kStep);
  }

  const liberty::game::CameraPose pose = camera.pose();
  REQUIRE(pose.position.y >= 0.0f);
}
