#include "liberty/game/traffic_fleet.hpp"

#include <algorithm>
#include <cmath>
#include <limits>
#include <span>
#include <utility>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>

namespace liberty::game {

namespace {

constexpr int kMaxRouteHops = 8;

glm::vec2 direction_of(const Lane& lane) {
  const glm::vec2 delta = lane.end - lane.start;
  const float length = glm::length(delta);
  if (length < 1.0e-5f) {
    return glm::vec2(0.0f, 1.0f);
  }
  return delta / length;
}

glm::vec3 spawn_position(const VehicleConfig& config, const glm::vec2& point) {
  return glm::vec3(point.x,
                   config.wheel_radius + config.suspension_rest_length +
                       config.half_extents.y,
                   point.y);
}

/// La parada en la línea se mide desde el morro del vehículo, así que el FSM
/// necesita la mitad de la longitud del chasis y el retranqueo de la línea.
IntersectionFsmConfig fsm_config_for(const VehicleConfig& vehicle,
                                     float stop_line_offset) {
  IntersectionFsmConfig config;
  config.front_offset = vehicle.half_extents.z;
  config.stop_line_offset = stop_line_offset;
  return config;
}

}  // namespace

TrafficFleet::TrafficFleet(physics::PhysicsWorld& world,
                           const RoadNetwork& network,
                           const VehicleConfig& vehicle_config,
                           const std::vector<TrafficCarSpawn>& spawns,
                           const TrafficFleetConfig& config)
    : world_(&world), network_(&network), config_(config) {
  // Configuración no finita: valores por defecto de TrafficFleetConfig.
  if (!std::isfinite(config_.idm_horizon)) {
    config_.idm_horizon = 1.0f;
  }
  if (!std::isfinite(config_.car_length)) {
    config_.car_length = 4.0f;
  }
  if (!std::isfinite(config_.stop_line_offset)) {
    config_.stop_line_offset = 2.6f;
  }
  if (!std::isfinite(config_.emergency_range)) {
    config_.emergency_range = 60.0f;
  }
  cars_.reserve(spawns.size());
  snapshots_.resize(spawns.size());
  for (const TrafficCarSpawn& spawn : spawns) {
    const Lane& lane = network.lane(spawn.lane);
    Car car{
        std::make_unique<VehicleController>(
            world, vehicle_config,
            spawn_position(vehicle_config,
                           network.point_at(spawn.lane, spawn.progress)),
            network.heading_at(spawn.lane)),
        LaneFollower(network, spawn.lane, spawn.progress),
        IdmModel(),
        VehicleInput{},
        std::numeric_limits<float>::infinity(),
        0.0f,
        0.0f,
        spawn.lane,
        0,
        IntersectionFsm(config_.signal,
                        fsm_config_for(vehicle_config,
                                       config_.stop_line_offset)),
        spawn.emergency};
    car.idm.set_desired_speed(lane.speed_limit);
    if (spawn.initial_speed > 0.0f && std::isfinite(spawn.initial_speed)) {
      const float heading = network.heading_at(spawn.lane);
      world.set_linear_velocity(
          car.vehicle->body(),
          glm::vec3(std::sin(heading) * spawn.initial_speed, 0.0f,
                    std::cos(heading) * spawn.initial_speed));
    }
    cars_.push_back(std::move(car));
  }
}

void TrafficFleet::update(float dt) {
  // dt no finito (NaN/±inf) no debe envenenar física ni IA: paso de 0.
  const float step_dt = std::isfinite(dt) ? dt : 0.0f;
  if (config_.signal != nullptr) {
    config_.signal->update(step_dt);
  }
  update_lod_and_preemption(step_dt);
  // Foto del tick: ningún mando ve el avance de otro coche ya procesado, así
  // el orden de iteración (y el de creación) no altera la simulación.
  for (std::size_t i = 0; i < cars_.size(); ++i) {
    const Car& car = cars_[i];
    const glm::vec3 velocity = car.vehicle->velocity();
    snapshots_[i].lane = car.follower.lane();
    snapshots_[i].progress = car.follower.progress();
    snapshots_[i].velocity_x = velocity.x;
    snapshots_[i].velocity_z = velocity.z;
  }
  for (std::size_t i = 0; i < cars_.size(); ++i) {
    // Los coches en Interval/Data no recalculan su mando todos los ticks:
    // la cadencia real de `should_step_tier` es lo que limita el coste de
    // IA por nivel de detalle (antes se llamaba a compute_command siempre).
    if (traffic::TrafficLodSolver::should_step_tier(
            cars_[i].lod_tier, tick_index_, static_cast<std::uint32_t>(i))) {
      compute_command(i, step_dt);
    }
  }
  for (Car& car : cars_) {
    car.vehicle->update(car.input, step_dt);
  }
  world_->step(step_dt);
  ++tick_index_;
}

std::size_t TrafficFleet::car_count() const { return cars_.size(); }

glm::vec3 TrafficFleet::car_position(std::size_t index) const {
  return cars_.at(index).vehicle->position();
}

float TrafficFleet::car_speed(std::size_t index) const {
  return cars_.at(index).vehicle->speed();
}

LaneId TrafficFleet::car_lane(std::size_t index) const {
  return cars_.at(index).follower.lane();
}

float TrafficFleet::car_progress(std::size_t index) const {
  return cars_.at(index).follower.progress();
}

float TrafficFleet::gap_ahead(std::size_t index) const {
  return cars_.at(index).gap;
}

float TrafficFleet::target_speed(std::size_t index) const {
  return cars_.at(index).target_speed;
}

std::size_t TrafficFleet::lane_changes(std::size_t index) const {
  return cars_.at(index).lane_changes;
}

IntersectionState TrafficFleet::intersection_state(std::size_t index) const {
  return cars_.at(index).fsm.state();
}

std::size_t TrafficFleet::crossings(std::size_t index) const {
  return cars_.at(index).fsm.crossings();
}

std::size_t TrafficFleet::red_crossings(std::size_t index) const {
  return cars_.at(index).fsm.red_crossings();
}

bool TrafficFleet::is_emergency(std::size_t index) const {
  return cars_.at(index).emergency;
}

traffic::LodTier TrafficFleet::car_lod_tier(std::size_t index) const {
  return cars_.at(index).lod_tier;
}

std::uint32_t TrafficFleet::lod_used_full() const {
  return lod_solver_.used_full();
}

std::uint32_t TrafficFleet::lod_used_simplified() const {
  return lod_solver_.used_simplified();
}

traffic::SignalPhase TrafficFleet::preempt_phase() const {
  return preempt_fsm_.phase();
}

void TrafficFleet::update_lod_and_preemption(float dt) {
  lod_solver_.begin_frame();
  preempt_fsm_.begin_tick();

  std::size_t sample_count = 0;
  glm::vec2 crossing(0.0f, 0.0f);
  bool have_crossing = false;
  for (Car& car : cars_) {
    const Lane& lane = network_->lane(car.follower.lane());
    const glm::vec3 position = car.vehicle->position();
    const float dist_to_crossing =
        glm::length(glm::vec2(lane.end.x - position.x, lane.end.y - position.z));
    car.lod_tier = lod_solver_.evaluate_tier(dist_to_crossing, car.lod_tier);

    const float remaining = lane.length - car.follower.progress();
    if (car.emergency && remaining <= config_.emergency_range) {
      const glm::vec3 velocity = car.vehicle->velocity();
      glm::vec2 forward(velocity.x, velocity.z);
      if (glm::length(forward) < 1.0e-4f) {
        forward = direction_of(lane);
      }
      if (sample_count < preempt_samples_.size()) {
        preempt_samples_[sample_count++] = {{position.x, position.z},
                                            {forward.x, forward.y}, true};
      }
      if (!have_crossing) {
        crossing = lane.end;
        have_crossing = true;
      }
      const auto car_index =
          static_cast<std::uint32_t>(static_cast<std::size_t>(&car - cars_.data()));
      static_cast<void>(preempt_fsm_.register_approach(
          car_index,
          traffic::IntersectionPreemptionFsm::classify_axis({forward.x, forward.y})));
    }
  }

  if (sample_count > 0) {
    static_cast<void>(preempt_fsm_.evaluate_corridor_approaches(
        {crossing.x, crossing.y},
        std::span<const traffic::EmergencyApproachSample>(preempt_samples_.data(),
                                                          sample_count),
        dt));
  } else {
    static_cast<void>(preempt_fsm_.step(dt));
  }
}

const VehicleController& TrafficFleet::vehicle(std::size_t index) const {
  return *cars_.at(index).vehicle;
}

float TrafficFleet::route_gap(const CarSnapshot& from,
                              const CarSnapshot& to) const {
  const LaneId from_lane = from.lane;
  const LaneId target_lane = to.lane;

  if (from_lane == target_lane) {
    const float ahead = to.progress - from.progress;
    return ahead > 0.0f ? ahead : std::numeric_limits<float>::infinity();
  }

  // Distancia hasta el final del carril actual y longitud de cada carril
  // intermedio, hasta encontrar el carril del líder.
  float distance = std::max(
      network_->lane(from_lane).length - from.progress, 0.0f);
  LaneId id = from_lane;
  for (int hop = 0; hop < kMaxRouteHops; ++hop) {
    const Lane& lane = network_->lane(id);
    if (lane.next.empty()) {
      return std::numeric_limits<float>::infinity();
    }
    id = lane.next.front();
    if (id == target_lane) {
      return distance + std::max(to.progress, 0.0f);
    }
    distance += network_->lane(id).length;
  }
  return std::numeric_limits<float>::infinity();
}

void TrafficFleet::compute_command(std::size_t index, float dt) {
  Car& car = cars_[index];
  const CarSnapshot& self = snapshots_[index];
  const glm::vec3 position = car.vehicle->position();
  const glm::vec3 velocity = car.vehicle->velocity();
  const LaneId lane_id = self.lane;
  const Lane& lane = network_->lane(lane_id);
  car.idm.set_desired_speed(lane.speed_limit);

  float best_gap = std::numeric_limits<float>::infinity();
  float leader_speed = 0.0f;
  for (std::size_t other = 0; other < cars_.size(); ++other) {
    if (other == index) {
      continue;
    }
    const CarSnapshot& ahead = snapshots_[other];
    const float gap = route_gap(self, ahead);
    if (gap < best_gap) {
      best_gap = gap;
      const glm::vec2 direction = direction_of(network_->lane(ahead.lane));
      leader_speed =
          glm::dot(glm::vec2(ahead.velocity_x, ahead.velocity_z), direction);
    }
  }
  car.gap = best_gap;
  car.leader_speed = leader_speed;

  // El vehículo de emergencia pide preempción al acercarse a la intersección,
  // pero solo si su eje es el que `preempt_fsm_` ya resolvió como ganador
  // este tick (un solo árbitro de conflictos de ejes, nunca uno por coche):
  // así nunca compiten dos ejes por el mismo semáforo en el mismo paso.
  if (car.emergency && config_.signal != nullptr &&
      lane.length - self.progress <= config_.emergency_range &&
      preempt_fsm_.preempt_active() &&
      preempt_fsm_.preempted_axis() ==
          traffic::IntersectionPreemptionFsm::classify_axis(
              {direction_of(lane).x, direction_of(lane).y})) {
    config_.signal->request_priority(lane_id);
  }

  const float free_gap = std::isfinite(best_gap) ? best_gap - config_.car_length
                                                 : best_gap;
  const float speed = car.vehicle->speed();
  const float acceleration = car.idm.acceleration(speed, free_gap, leader_speed);
  car.target_speed = std::clamp(speed + acceleration * config_.idm_horizon, 0.0f,
                                lane.speed_limit);

  // La intersección impone un límite adicional (0 en rojo hasta la línea).
  const float intersection_limit = car.fsm.update(
      *network_, lane_id, self.progress, speed, dt);
  car.target_speed = std::min(car.target_speed, intersection_limit);

  car.follower.set_speed_limit_override(car.target_speed);
  car.input = car.follower.update(position, velocity, car.vehicle->heading(), dt);

  const LaneId current_lane = car.follower.lane();
  if (current_lane != car.last_lane) {
    ++car.lane_changes;
    car.last_lane = current_lane;
  }
}

}  // namespace liberty::game
