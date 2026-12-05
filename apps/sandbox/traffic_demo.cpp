#include "traffic_demo.hpp"

#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <limits>
#include <vector>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/road_network.hpp"
#include "liberty/game/traffic_fleet.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

using liberty::game::LaneId;
using liberty::game::RoadNetwork;
using liberty::game::TrafficCarSpawn;
using liberty::game::TrafficFleet;
using liberty::game::VehicleConfig;
using liberty::physics::PhysicsWorld;

constexpr float kStep = 1.0f / 60.0f;
constexpr float kInfinity = std::numeric_limits<float>::infinity();

/// Diez minutos simulados a 60 Hz.
constexpr int kTenMinutes = 10 * 60 * 60;
/// Ventana de régimen que se mide al final de cada escenario.
constexpr int kSteadyWindow = 60 * 60;

void add_ground(PhysicsWorld& world, float half_z) {
  world.add_static_box(glm::vec3(600.0f, 0.5f, half_z),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

float center_distance(const TrafficFleet& fleet, std::size_t a,
                      std::size_t b) {
  return glm::length(fleet.car_position(a) - fleet.car_position(b));
}

/// Escenario 1: veinte coches en una recta de 20 km. El de cabeza no tiene
/// líder; los demás arrancan apiñados a 20 m y deben abrirse hasta la
/// separación de equilibrio del IDM. Se mide el último minuto.
void straight_scenario(int& failures) {
  PhysicsWorld world;
  add_ground(world, 12000.0f);
  RoadNetwork network;
  const auto a = network.add_node(glm::vec2(0.0f, 0.0f));
  const auto b = network.add_node(glm::vec2(0.0f, 20000.0f));
  const LaneId lane = network.add_lane(a, b);

  std::vector<TrafficCarSpawn> spawns;
  spawns.reserve(20);
  for (int i = 0; i < 20; ++i) {
    spawns.push_back({lane, 5.0f + 20.0f * static_cast<float>(i)});
  }
  TrafficFleet fleet(world, network, VehicleConfig{}, spawns);

  constexpr int kWarmup = kTenMinutes - kSteadyWindow;
  float min_center_gap = kInfinity;
  std::vector<float> gap_min(20, kInfinity);
  std::vector<float> gap_max(20, 0.0f);
  std::vector<float> gap_sum(20, 0.0f);
  std::vector<int> gap_samples(20, 0);
  float speed_sum = 0.0f;
  int speed_samples = 0;
  double update_ns = 0.0;

  for (int step = 0; step < kTenMinutes; ++step) {
    const auto start = std::chrono::steady_clock::now();
    fleet.update(kStep);
    update_ns += static_cast<double>(
        std::chrono::duration_cast<std::chrono::nanoseconds>(
            std::chrono::steady_clock::now() - start)
            .count());
    for (std::size_t i = 0; i < fleet.car_count(); ++i) {
      for (std::size_t j = i + 1; j < fleet.car_count(); ++j) {
        min_center_gap = std::min(min_center_gap, center_distance(fleet, i, j));
      }
      if (step >= kWarmup) {
        speed_sum += fleet.car_speed(i);
        ++speed_samples;
        const float gap = fleet.gap_ahead(i);
        if (std::isfinite(gap)) {
          gap_min[i] = std::min(gap_min[i], gap);
          gap_max[i] = std::max(gap_max[i], gap);
          gap_sum[i] += gap;
          ++gap_samples[i];
        }
      }
    }
  }

  float worst_oscillation = 0.0f;
  float tightest_gap = kInfinity;
  for (std::size_t i = 0; i < fleet.car_count(); ++i) {
    if (gap_samples[i] == 0) {
      continue;
    }
    const float mean = gap_sum[i] / static_cast<float>(gap_samples[i]);
    tightest_gap = std::min(tightest_gap, gap_min[i]);
    worst_oscillation =
        std::max(worst_oscillation, (gap_max[i] - gap_min[i]) / mean);
  }
  const float average_speed =
      speed_sum / static_cast<float>(std::max(speed_samples, 1));

  std::printf(
      "trafico: recta coches=20 pasos=%d separacion_min=%.2fm "
      "separacion_regimen=%.2fm oscilacion=%.3f velocidad_media=%.2fm/s "
      "paso=%.1fus\n",
      kTenMinutes, static_cast<double>(min_center_gap),
      static_cast<double>(tightest_gap), static_cast<double>(worst_oscillation),
      static_cast<double>(average_speed),
      update_ns / (1000.0 * static_cast<double>(kTenMinutes)));

  if (min_center_gap <= 2.0f || worst_oscillation >= 0.25f ||
      average_speed <= 8.0f) {
    ++failures;
  }
}

/// Escenario 2: veinte coches repartidos en el anillo de 100 m de lado. Hay
/// cuatro carriles de 100 m unidos en ciclo; la densidad es alta, así que la
/// flota circula por debajo del límite y debe hacerlo sin solaparse.
void ring_scenario(int& failures) {
  PhysicsWorld world;
  add_ground(world, 600.0f);
  const RoadNetwork network = RoadNetwork::make_ring(100.0f);

  std::vector<TrafficCarSpawn> spawns;
  spawns.reserve(20);
  for (int side = 0; side < 4; ++side) {
    for (int slot = 0; slot < 5; ++slot) {
      spawns.push_back({static_cast<LaneId>(side),
                        5.0f + 20.0f * static_cast<float>(slot)});
    }
  }
  TrafficFleet fleet(world, network, VehicleConfig{}, spawns);

  constexpr int kWarmup = kTenMinutes - kSteadyWindow;
  float min_center_gap = kInfinity;
  float speed_sum = 0.0f;
  int speed_samples = 0;
  double update_ns = 0.0;

  for (int step = 0; step < kTenMinutes; ++step) {
    const auto start = std::chrono::steady_clock::now();
    fleet.update(kStep);
    update_ns += static_cast<double>(
        std::chrono::duration_cast<std::chrono::nanoseconds>(
            std::chrono::steady_clock::now() - start)
            .count());
    for (std::size_t i = 0; i < fleet.car_count(); ++i) {
      for (std::size_t j = i + 1; j < fleet.car_count(); ++j) {
        min_center_gap = std::min(min_center_gap, center_distance(fleet, i, j));
      }
      if (step >= kWarmup) {
        speed_sum += fleet.car_speed(i);
        ++speed_samples;
      }
    }
  }

  std::size_t changes = 0;
  for (std::size_t i = 0; i < fleet.car_count(); ++i) {
    changes += fleet.lane_changes(i);
  }
  const float average_speed =
      speed_sum / static_cast<float>(std::max(speed_samples, 1));

  std::printf(
      "trafico: anillo coches=20 pasos=%d separacion_min=%.2fm "
      "velocidad_media=%.2fm/s cambios=%zu paso=%.1fus\n",
      kTenMinutes, static_cast<double>(min_center_gap),
      static_cast<double>(average_speed), changes,
      update_ns / (1000.0 * static_cast<double>(kTenMinutes)));

  if (min_center_gap <= 2.0f || average_speed <= 2.0f || changes < 80) {
    ++failures;
  }
}

}  // namespace

int run_traffic_metrics() {
  int failures = 0;
  straight_scenario(failures);
  ring_scenario(failures);
  return failures == 0 ? 0 : 2;
}
