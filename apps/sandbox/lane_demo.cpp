#include "lane_demo.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>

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

int run_lane_metrics() {
  const VehicleConfig config;
  int failures = 0;

  // 1. Carril norte completo y continuacion recta en el cruce.
  {
    PhysicsWorld world;
    add_ground(world);
    const RoadNetwork network = RoadNetwork::make_cross(40.0f);
    const LaneId lane = 0;
    const glm::vec2 start = network.point_at(lane, 8.0f);
    VehicleController vehicle(world, config, spawn_at(config, start),
                              network.heading_at(lane));
    LaneFollower follower(network, lane, 8.0f);
    settle(world, vehicle);

    const LaneId continuation = network.lane(lane).next.front();
    float max_lateral = 0.0f;
    int steps = 0;
    bool advanced = false;
    for (int i = 0; i < 1500; ++i) {
      const VehicleInput input =
          follower.update(vehicle.position(), vehicle.velocity(),
                          vehicle.heading(), kStep);
      vehicle.update(input, kStep);
      world.step(kStep);
      max_lateral = std::max(max_lateral, std::abs(follower.lateral_error()));
      if (follower.lane() == continuation) {
        advanced = true;
        steps = i + 1;
        break;
      }
    }
    const float seconds = static_cast<float>(steps) * kStep;
    std::printf("lane: cruz desviacion_max=%.2fm cruce=%.2fs\n",
                static_cast<double>(max_lateral),
                static_cast<double>(seconds));
    if (!advanced || max_lateral >= 0.9f) {
      ++failures;
    }
  }

  // 2. Correccion de un desplazamiento lateral inicial de 1,2 m.
  {
    PhysicsWorld world;
    add_ground(world);
    const RoadNetwork network = RoadNetwork::make_cross(40.0f);
    const LaneId lane = 0;
    const glm::vec2 start = network.point_at_offset(lane, 6.0f, 1.2f);
    VehicleController vehicle(world, config, spawn_at(config, start),
                              network.heading_at(lane));
    LaneFollower follower(network, lane, 6.0f);
    settle(world, vehicle);

    follower.update(vehicle.position(), vehicle.velocity(), vehicle.heading(),
                    kStep);
    const float initial = std::abs(follower.lateral_error());
    for (int i = 0; i < 240; ++i) {
      const VehicleInput input =
          follower.update(vehicle.position(), vehicle.velocity(),
                          vehicle.heading(), kStep);
      vehicle.update(input, kStep);
      world.step(kStep);
    }
    const float final_error = std::abs(follower.lateral_error());
    std::printf("lane: correccion inicial=%.2fm final=%.2fm\n",
                static_cast<double>(initial),
                static_cast<double>(final_error));
    if (initial < 0.9f || final_error >= 0.3f) {
      ++failures;
    }
  }

  // 3. Limite de velocidad del carril (8 m/s) en recta larga.
  {
    PhysicsWorld world;
    add_ground(world);
    RoadNetwork network;
    const auto a = network.add_node(glm::vec2(0.0f, 0.0f));
    const auto b = network.add_node(glm::vec2(0.0f, 220.0f));
    const LaneId lane = network.add_lane(a, b, 0.0f, 8.0f);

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
    std::printf("lane: limite objetivo=8.0m/s max=%.2fm/s final=%.2fm/s\n",
                static_cast<double>(max_speed),
                static_cast<double>(vehicle.speed()));
    if (max_speed >= 9.5f || std::abs(vehicle.speed() - 8.0f) >= 1.0f) {
      ++failures;
    }
  }

  return failures == 0 ? 0 : 2;
}
