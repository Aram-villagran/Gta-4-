#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <cmath>

#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/lane_follower.hpp"
#include "liberty/game/road_network.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

using liberty::game::LaneFollower;
using liberty::game::LaneId;
using liberty::game::RoadNetwork;
using liberty::game::VehicleConfig;
using liberty::game::VehicleController;
using liberty::game::VehicleInput;
using liberty::physics::PhysicsWorld;

constexpr float kStep = 1.0f / 60.0f;

void add_ground(PhysicsWorld& world) {
  world.add_static_box(glm::vec3(600.0f, 0.5f, 600.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

glm::vec3 spawn_at(const VehicleConfig& config, const glm::vec2& point) {
  return glm::vec3(point.x,
                   config.wheel_radius + config.suspension_rest_length +
                       config.half_extents.y,
                   point.y);
}

void settle(PhysicsWorld& world, VehicleController& vehicle) {
  const VehicleInput idle{};
  for (int i = 0; i < 60; ++i) {
    vehicle.update(idle, kStep);
    world.step(kStep);
  }
}

}  // namespace

TEST_CASE("carril: sigue el carril recto y pasa al siguiente", "[lane]") {
  PhysicsWorld world;
  add_ground(world);
  const RoadNetwork network = RoadNetwork::make_cross(40.0f);
  const VehicleConfig config;

  const LaneId start_lane = 0;  // brazo norte, hacia -Z
  const glm::vec2 start = network.point_at(start_lane, 8.0f);
  VehicleController vehicle(world, config, spawn_at(config, start),
                            network.heading_at(start_lane));
  LaneFollower follower(network, start_lane, 8.0f);
  settle(world, vehicle);

  const LaneId continuation = network.lane(start_lane).next.front();
  float max_lateral = 0.0f;
  bool advanced = false;
  for (int i = 0; i < 900 && !advanced; ++i) {
    const VehicleInput input =
        follower.update(vehicle.position(), vehicle.velocity(),
                        vehicle.heading(), kStep);
    vehicle.update(input, kStep);
    world.step(kStep);
    max_lateral = std::max(max_lateral, std::abs(follower.lateral_error()));
    advanced = follower.lane() == continuation;
  }

  REQUIRE(advanced);
  REQUIRE(max_lateral < 0.9f);
  // El punto de mira ya apunta al brazo sur, en la misma linea x = -1,75.
  REQUIRE(std::abs(vehicle.position().x + 1.75f) < 0.6f);
}

TEST_CASE("carril: corrige un desplazamiento lateral inicial", "[lane]") {
  PhysicsWorld world;
  add_ground(world);
  const RoadNetwork network = RoadNetwork::make_cross(40.0f);
  const VehicleConfig config;

  const LaneId start_lane = 0;
  const glm::vec2 start = network.point_at_offset(start_lane, 6.0f, 1.2f);
  VehicleController vehicle(world, config, spawn_at(config, start),
                            network.heading_at(start_lane));
  LaneFollower follower(network, start_lane, 6.0f);
  settle(world, vehicle);

  const VehicleInput first = follower.update(
      vehicle.position(), vehicle.velocity(), vehicle.heading(), kStep);
  const float initial_error = std::abs(follower.lateral_error());
  REQUIRE(initial_error > 0.9f);

  vehicle.update(first, kStep);
  world.step(kStep);
  for (int i = 0; i < 240; ++i) {
    const VehicleInput input =
        follower.update(vehicle.position(), vehicle.velocity(),
                        vehicle.heading(), kStep);
    vehicle.update(input, kStep);
    world.step(kStep);
  }

  REQUIRE(std::abs(follower.lateral_error()) < 0.3f);
}

TEST_CASE("carril: respeta el limite de velocidad del carril", "[lane]") {
  PhysicsWorld world;
  add_ground(world);
  RoadNetwork network;
  const auto a = network.add_node(glm::vec2(0.0f, 0.0f));
  const auto b = network.add_node(glm::vec2(0.0f, 220.0f));
  const LaneId lane = network.add_lane(a, b, 0.0f, 8.0f);

  const VehicleConfig config;
  const glm::vec2 start = network.point_at(lane, 10.0f);
  VehicleController vehicle(world, config, spawn_at(config, start),
                            network.heading_at(lane));
  LaneFollower follower(network, lane, 10.0f);
  settle(world, vehicle);

  float max_speed = 0.0f;
  for (int i = 0; i < 600; ++i) {
    const VehicleInput input =
        follower.update(vehicle.position(), vehicle.velocity(),
                        vehicle.heading(), kStep);
    vehicle.update(input, kStep);
    world.step(kStep);
    if (i > 180) {
      max_speed = std::max(max_speed, vehicle.speed());
    }
  }

  REQUIRE(max_speed < 9.5f);
  REQUIRE(std::abs(vehicle.speed() - 8.0f) < 1.0f);
  REQUIRE(std::abs(follower.target_speed() - 8.0f) < 0.01f);
}

TEST_CASE("carril: el limite externo prevalece sobre el del carril", "[lane]") {
  PhysicsWorld world;
  add_ground(world);
  RoadNetwork network;
  const auto a = network.add_node(glm::vec2(0.0f, 0.0f));
  const auto b = network.add_node(glm::vec2(0.0f, 220.0f));
  const LaneId lane = network.add_lane(a, b);  // limite por defecto 13,9 m/s

  const VehicleConfig config;
  const glm::vec2 start = network.point_at(lane, 10.0f);
  VehicleController vehicle(world, config, spawn_at(config, start),
                            network.heading_at(lane));
  LaneFollower follower(network, lane, 10.0f);
  follower.set_speed_limit_override(5.0f);
  settle(world, vehicle);

  for (int i = 0; i < 600; ++i) {
    const VehicleInput input =
        follower.update(vehicle.position(), vehicle.velocity(),
                        vehicle.heading(), kStep);
    vehicle.update(input, kStep);
    world.step(kStep);
  }

  REQUIRE(std::abs(follower.target_speed() - 5.0f) < 0.01f);
  REQUIRE(std::abs(vehicle.speed() - 5.0f) < 1.0f);
}
