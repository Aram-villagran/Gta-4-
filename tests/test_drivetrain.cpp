#include <catch2/catch_test_macros.hpp>

#include <cmath>

#include "liberty/game/drivetrain.hpp"
#include "liberty/game/vehicle_config.hpp"

namespace {

constexpr float kStep = 1.0f / 60.0f;
constexpr float kTorqueEpsilon = 1.0e-4f;
constexpr float kRpmEpsilon = 1.0e-3f;

liberty::game::VehicleConfig default_config() {
  return liberty::game::VehicleConfig{};
}

}  // namespace

// Sin acelerador el motor gira al ralentí pero no entrega par.
TEST_CASE("transmision: sin acelerador no entrega par", "[vehicle]") {
  const liberty::game::VehicleConfig config = default_config();
  liberty::game::Drivetrain drivetrain(config);

  const float torque = drivetrain.update(0.0f, 0.0f, kStep);
  const float rpm = drivetrain.rpm();

  REQUIRE(std::abs(torque) < kTorqueEpsilon);
  REQUIRE(std::abs(rpm - config.idle_rpm) < kRpmEpsilon);
}

// A igual velocidad y régimen, más acelerador implica más par.
TEST_CASE("transmision: mas acelerador entrega mas par", "[vehicle]") {
  const liberty::game::VehicleConfig config = default_config();
  liberty::game::Drivetrain half_throttle_drivetrain(config);
  liberty::game::Drivetrain quarter_throttle_drivetrain(config);

  const float half_throttle_torque =
      half_throttle_drivetrain.update(0.5f, 0.0f, kStep);
  const float quarter_throttle_torque =
      quarter_throttle_drivetrain.update(0.25f, 0.0f, kStep);

  REQUIRE(half_throttle_torque > quarter_throttle_torque);
  REQUIRE(quarter_throttle_torque > 0.0f);
}

// Acelerando de 0 a 40 m/s la caja debe encadenar varias subidas de marcha sin
// que el régimen supere el corte.
TEST_CASE("transmision: sube de marcha al llegar al regimen", "[vehicle]") {
  const liberty::game::VehicleConfig config = default_config();
  liberty::game::Drivetrain drivetrain(config);

  for (int i = 0; i <= 400; ++i) {
    const float speed = static_cast<float>(i) * 0.1f;
    drivetrain.update(1.0f, speed, kStep);
  }

  // A 40 m/s la caja queda en cuarta (la quinta necesitaría ~46 m/s para
  // superar el corte) y el régimen es el teórico de esa marcha, no un rango
  // laxo entre ralentí y corte.
  const int final_gear = drivetrain.gear();
  const float final_rpm = drivetrain.rpm();
  constexpr float kPi = 3.14159265358979323846f;
  const float expected_rpm = 40.0f / config.wheel_radius *
                             config.gear_ratios[3] * config.final_drive * 60.0f /
                             (2.0f * kPi);

  REQUIRE(final_gear == 4);
  REQUIRE(std::abs(final_rpm - expected_rpm) < 0.5f);
  REQUIRE(final_rpm < config.upshift_rpm);
  REQUIRE(final_rpm > config.downshift_rpm);
}

// Mientras dura el cambio el par es nulo; al agotarse el temporizador vuelve a
// haber tracción.
TEST_CASE("transmision: el cambio corta el par", "[vehicle]") {
  const liberty::game::VehicleConfig config = default_config();
  liberty::game::Drivetrain drivetrain(config);

  // A 20 m/s en primera el régimen pide subida de marcha.
  drivetrain.update(1.0f, 20.0f, kStep);

  REQUIRE(drivetrain.shifting());
  REQUIRE(drivetrain.wheel_torque() == 0.0f);

  int steps = 0;
  while (drivetrain.shifting() && steps < 1000) {
    drivetrain.update(1.0f, 20.0f, kStep);
    ++steps;
  }

  REQUIRE(!drivetrain.shifting());

  // El paso que agota el temporizador aún entrega cero; el siguiente ya tracciona.
  const float torque = drivetrain.update(1.0f, 20.0f, kStep);

  REQUIRE(torque > 0.0f);
  REQUIRE(drivetrain.wheel_torque() > 0.0f);
}

// Regresión: detenerse en una marcha alta (frenada a fondo o choque) deja la
// caja en primera para volver a arrancar con par.
TEST_CASE("transmision: detenido en marcha alta vuelve a primera", "[vehicle]") {
  const liberty::game::VehicleConfig config = default_config();
  liberty::game::Drivetrain drivetrain(config);
  float speed = 0.0f;
  for (int i = 0; i < 60 * 30 && drivetrain.gear() < 4; ++i) {
    speed += 3.0f * kStep;
    drivetrain.update(1.0f, speed, kStep);
  }
  REQUIRE(drivetrain.gear() >= 4);

  for (int i = 0; i < 60; ++i) {
    drivetrain.update(0.0f, 0.0f, kStep);
  }
  REQUIRE(drivetrain.gear() == 1);
}
