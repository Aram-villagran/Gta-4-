#include <catch2/catch_test_macros.hpp>

#include <cmath>

#include "liberty/game/tire_model.hpp"
#include "liberty/game/vehicle_config.hpp"

namespace {

constexpr float kLoad = 5000.0f;

[[nodiscard]] liberty::game::TireModel default_model() {
  const liberty::game::VehicleConfig config;
  return liberty::game::TireModel(config);
}

[[nodiscard]] float longitudinal_at(const liberty::game::TireModel& model,
                                    const float slip_ratio) {
  return model.evaluate(liberty::game::TireInput{slip_ratio, 0.0f, kLoad})
      .longitudinal;
}

[[nodiscard]] float lateral_at(const liberty::game::TireModel& model,
                               const float slip_angle) {
  return model.evaluate(liberty::game::TireInput{0.0f, slip_angle, kLoad})
      .lateral;
}

}  // namespace

// Sin deslizamiento el neumatico no genera fuerza: la curva pasa por (0, 0).
TEST_CASE("neumatico: sin deslizamiento no hay fuerza", "[vehicle]") {
  const liberty::game::TireModel model = default_model();

  const liberty::game::TireForce force =
      model.evaluate(liberty::game::TireInput{0.0f, 0.0f, kLoad});

  REQUIRE(std::abs(force.longitudinal) < 1e-3f);
  REQUIRE(std::abs(force.lateral) < 1e-3f);
}

// El signo de cada deslizamiento debe mandar en su componente de fuerza.
TEST_CASE("neumatico: el signo del deslizamiento manda", "[vehicle]") {
  const liberty::game::TireModel model = default_model();

  REQUIRE(longitudinal_at(model, 0.1f) > 0.0f);
  REQUIRE(longitudinal_at(model, -0.1f) < 0.0f);
  REQUIRE(lateral_at(model, 0.1f) > 0.0f);
  REQUIRE(lateral_at(model, -0.1f) < 0.0f);
}

// La curva debe crecer, pasar por un maximo y caer: la fuerza en el pico es
// mayor que a bajo deslizamiento y que muy por encima de el.
TEST_CASE("neumatico: la fuerza tiene un pico", "[vehicle]") {
  const liberty::game::TireModel model = default_model();

  const float fx_low = std::abs(longitudinal_at(model, 0.02f));
  const float fx_mid = std::abs(longitudinal_at(model, 0.12f));
  const float fx_high = std::abs(longitudinal_at(model, 0.50f));

  REQUIRE(fx_mid > fx_low);
  REQUIRE(fx_mid > fx_high);

  // El maximo barrido debe caer cerca del pico objetivo configurado (0.12).
  float peak_slip = 0.0f;
  float peak_force = 0.0f;
  for (int i = 0; i <= 50; ++i) {
    const float slip = static_cast<float>(i) * 0.01f;
    const float magnitude = std::abs(longitudinal_at(model, slip));
    if (magnitude > peak_force) {
      peak_force = magnitude;
      peak_slip = slip;
    }
  }
  REQUIRE(peak_slip > 0.06f);
  REQUIRE(peak_slip < 0.25f);

  const float fy_low = std::abs(lateral_at(model, 0.02f));
  const float fy_peak = std::abs(lateral_at(model, 0.14f));
  const float fy_high = std::abs(lateral_at(model, 0.6f));

  REQUIRE(fy_peak > fy_low);
  REQUIRE(fy_peak > fy_high);
}

// La resultante combinada no puede superar mu * Fz y sin carga no hay fuerza.
TEST_CASE("neumatico: respeta el circulo de friccion", "[vehicle]") {
  liberty::game::VehicleConfig config;
  config.tire_friction = 1.0f;
  const liberty::game::TireModel model(config);

  const liberty::game::TireForce force =
      model.evaluate(liberty::game::TireInput{0.2f, 0.2f, 6000.0f});
  const float magnitude = std::sqrt(force.longitudinal * force.longitudinal +
                                    force.lateral * force.lateral);
  REQUIRE(magnitude <= 6000.0f + 1e-3f);

  const liberty::game::TireForce unloaded =
      model.evaluate(liberty::game::TireInput{0.2f, 0.2f, 0.0f});
  REQUIRE(unloaded.longitudinal == 0.0f);
  REQUIRE(unloaded.lateral == 0.0f);
}
