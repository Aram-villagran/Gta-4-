#include "vehicle_demo.hpp"

#include <algorithm>
#include <cmath>
#include <cstdio>

#include <glm/geometric.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/vehicle_config.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

constexpr float kStep = 1.0f / 60.0f;
constexpr int kSettleSteps = 180;
constexpr float kPi = 3.14159265358979323846f;

struct Scenario {
  liberty::physics::PhysicsWorld world;
  liberty::game::VehicleController vehicle;

  Scenario(const liberty::game::VehicleConfig& config, const glm::vec3& spawn)
      : vehicle(world, config, spawn) {}
};

glm::vec3 spawn_point(const liberty::game::VehicleConfig& config) {
  return glm::vec3(0.0f, config.wheel_radius + config.suspension_rest_length +
                              config.half_extents.y,
                   0.0f);
}

void add_ground(liberty::physics::PhysicsWorld& world) {
  world.add_static_box(glm::vec3(500.0f, 0.5f, 500.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
}

void settle(Scenario& scenario) {
  const liberty::game::VehicleInput idle{};
  for (int i = 0; i < kSettleSteps; ++i) {
    scenario.vehicle.update(idle, kStep);
    scenario.world.step(kStep);
  }
}

/// Punto medio del eje trasero en el plano, a partir de la pose del chasis.
/// El radio de giro se mide sobre su trayectoria: es el punto que usa el
/// modelo bicicleta cinemático.
glm::vec3 rear_axle(const liberty::game::VehicleController& vehicle,
                    float wheelbase) {
  const float heading = vehicle.heading();
  const glm::vec3 forward(std::sin(heading), 0.0f, std::cos(heading));
  return vehicle.position() - forward * (wheelbase * 0.5f);
}

float wrap_angle(float angle) {
  while (angle > kPi) {
    angle -= 2.0f * kPi;
  }
  while (angle < -kPi) {
    angle += 2.0f * kPi;
  }
  return angle;
}

/// Puente entre el aviso de contactos de la física y el vehículo.
void on_vehicle_contact(void* context,
                        const liberty::physics::ContactEvent& event) {
  static_cast<liberty::game::VehicleController*>(context)->handle_contact(event);
}

}  // namespace

int run_vehicle_demo() {
  const liberty::game::VehicleConfig config;
  const glm::vec3 spawn = spawn_point(config);

  int contacts = 0;
  {
    Scenario scenario(config, spawn);
    add_ground(scenario.world);
    settle(scenario);
    for (int i = 0; i < 4; ++i) {
      if (scenario.vehicle.wheel_contact(i)) {
        ++contacts;
      }
    }
    std::printf("vehicle: settle_y=%.3f contacts=%d gear=%d rpm=%.0f\n",
                static_cast<double>(scenario.vehicle.position().y), contacts,
                scenario.vehicle.gear(),
                static_cast<double>(scenario.vehicle.rpm()));
  }

  float zero_to_100 = -1.0f;
  int gear_at_100 = 0;
  float rpm_at_100 = 0.0f;
  {
    Scenario scenario(config, spawn);
    add_ground(scenario.world);
    settle(scenario);

    liberty::game::VehicleInput input{};
    input.throttle = 1.0f;
    for (int step = 0; step < 1200; ++step) {
      scenario.vehicle.update(input, kStep);
      scenario.world.step(kStep);
      if (scenario.vehicle.speed_kmh() >= 100.0f) {
        zero_to_100 = static_cast<float>(step + 1) * kStep;
        gear_at_100 = scenario.vehicle.gear();
        rpm_at_100 = scenario.vehicle.rpm();
        break;
      }
    }
  }
  if (zero_to_100 < 0.0f) {
    std::printf("vehicle: zero_to_100=not_reached contacts=%d\n", contacts);
  } else {
    std::printf("vehicle: zero_to_100=%.2fs gear=%d rpm=%.0f\n",
                static_cast<double>(zero_to_100), gear_at_100,
                static_cast<double>(rpm_at_100));
  }

  float brake_distance = -1.0f;
  float brake_time = -1.0f;
  {
    Scenario scenario(config, spawn);
    add_ground(scenario.world);
    settle(scenario);

    liberty::game::VehicleInput throttle{};
    throttle.throttle = 1.0f;
    for (int step = 0; step < 1200; ++step) {
      scenario.vehicle.update(throttle, kStep);
      scenario.world.step(kStep);
      if (scenario.vehicle.speed_kmh() >= 50.0f) {
        break;
      }
    }

    const float z_start = scenario.vehicle.position().z;
    liberty::game::VehicleInput brake{};
    brake.brake = 1.0f;
    for (int step = 0; step < 600; ++step) {
      scenario.vehicle.update(brake, kStep);
      scenario.world.step(kStep);
      if (scenario.vehicle.speed_kmh() <= 0.5f) {
        brake_time = static_cast<float>(step + 1) * kStep;
        break;
      }
    }
    brake_distance = scenario.vehicle.position().z - z_start;
  }
  std::printf("vehicle: brake_50kmh_distance=%.3fm time=%.3fs\n",
              static_cast<double>(brake_distance),
              static_cast<double>(brake_time));

  // Radio de giro estacionario: velocidad baja constante, volante a tope, y
  // medida de la trayectoria del eje trasero. El modelo de referencia es el
  // bicicleta cinemático: R = batalla / tan(ángulo de dirección).
  const float model_radius =
      config.wheelbase / std::tan(config.max_steer_angle);
  float steer_radius = -1.0f;
  {
    Scenario scenario(config, spawn);
    add_ground(scenario.world);
    settle(scenario);

    constexpr float kTargetSpeed = 0.5f;  // ~1.8 km/h
    scenario.world.set_linear_velocity(
        scenario.vehicle.body(), glm::vec3(0.0f, 0.0f, kTargetSpeed));

    liberty::game::VehicleInput input{};
    input.steer = 1.0f;

    float arc_length = 0.0f;
    float turned = 0.0f;
    float previous_heading = scenario.vehicle.heading();
    glm::vec3 previous_rear = rear_axle(scenario.vehicle, config.wheelbase);
    constexpr int kMeasureFrom = 240;  // 4 s para alcanzar el régimen
    constexpr int kTurnSteps = 420;
    for (int step = 0; step < kTurnSteps; ++step) {
      const float speed = scenario.vehicle.speed();
      input.throttle =
          std::clamp(0.10f + (kTargetSpeed - speed) * 0.80f, 0.0f, 0.80f);
      scenario.vehicle.update(input, kStep);
      scenario.world.step(kStep);

      const glm::vec3 rear = rear_axle(scenario.vehicle, config.wheelbase);
      if (step >= kMeasureFrom) {
        arc_length += glm::length(rear - previous_rear);
        turned += wrap_angle(scenario.vehicle.heading() - previous_heading);
      }
      previous_rear = rear;
      previous_heading = scenario.vehicle.heading();
    }
    if (std::abs(turned) > 0.05f) {
      steer_radius = arc_length / std::abs(turned);
    }
  }
  if (steer_radius > 0.0f) {
    const float error = (steer_radius - model_radius) / model_radius * 100.0f;
    std::printf("vehicle: steer_radius=%.2fm model=%.2fm error=%+.1f%%\n",
                static_cast<double>(steer_radius),
                static_cast<double>(model_radius),
                static_cast<double>(error));
  } else {
    std::printf("vehicle: steer_radius=not_measured\n");
  }

  const bool settled = contacts == 4;
  const bool accelerated = zero_to_100 >= 8.0f && zero_to_100 <= 9.0f;
  const bool braked = brake_distance >= 11.0f && brake_distance <= 13.0f;
  const bool steered =
      steer_radius > 0.0f &&
      std::abs(steer_radius - model_radius) <= 0.05f * model_radius;
  return (settled && accelerated && braked && steered) ? 0 : 2;
}

int run_vehicle_damage_demo() {
  using liberty::game::DamageZone;
  using liberty::game::VehicleDamage;

  const liberty::game::VehicleConfig config;
  Scenario scenario(config, spawn_point(config));
  add_ground(scenario.world);
  // Pared de frente, a 40 m: el coche llega con velocidad suficiente para que
  // el impacto cuente (umbral 2 m/s).
  scenario.world.add_static_box(glm::vec3(4.0f, 2.0f, 0.5f),
                                glm::vec3(0.0f, 2.0f, 40.0f));
  scenario.world.set_contact_callback(&on_vehicle_contact, &scenario.vehicle);
  settle(scenario);

  liberty::game::VehicleInput input{};
  input.throttle = 1.0f;

  float impact_kmh = -1.0f;
  int impact_step = -1;
  constexpr int kMaxSteps = 1200;
  for (int step = 0; step < kMaxSteps; ++step) {
    const float speed_before = scenario.vehicle.speed_kmh();
    scenario.vehicle.update(input, kStep);
    scenario.world.step(kStep);

    if (impact_step < 0 && scenario.vehicle.damage().total() > 0.0f) {
      impact_step = step;
      impact_kmh = speed_before;
    }
    // Tras el golpe, dos segundos para que el coche se asiente.
    if (impact_step >= 0 && step - impact_step > 120) {
      break;
    }
  }

  const VehicleDamage& damage = scenario.vehicle.damage();
  std::printf(
      "vehicle-damage: impact=%.1fkm/h total=%.3f engine=%.2f front=%.2f "
      "rear=%.2f left=%.2f right=%.2f\n",
      static_cast<double>(impact_kmh), static_cast<double>(damage.total()),
      static_cast<double>(damage.zone(DamageZone::engine)),
      static_cast<double>(damage.zone(DamageZone::front)),
      static_cast<double>(damage.zone(DamageZone::rear)),
      static_cast<double>(damage.zone(DamageZone::left)),
      static_cast<double>(damage.zone(DamageZone::right)));
  std::printf("vehicle-damage: torque_scale=%.2f steer_scale=%.2f pull=%.3f\n",
              static_cast<double>(damage.torque_scale()),
              static_cast<double>(damage.steer_scale()),
              static_cast<double>(damage.steer_pull()));

  return (impact_step >= 0 && damage.total() > 0.0f) ? 0 : 2;
}
