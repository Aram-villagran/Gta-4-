#include <catch2/catch_test_macros.hpp>

#include "liberty/core/frame_clock.hpp"

using liberty::core::FixedStepClock;
using liberty::core::FrameConfig;

namespace {

FrameConfig make_config(double dt, int max_steps, double clamp) {
  FrameConfig config;
  config.fixed_dt = dt;
  config.max_steps_per_advance = max_steps;
  config.max_elapsed_clamp = clamp;
  return config;
}

}  // namespace

TEST_CASE("reloj: produce pasos completos y alpha cero", "[time]") {
  FixedStepClock clock(make_config(0.25, 100, 1000.0));
  REQUIRE(clock.advance(1.0) == 4);
  REQUIRE(clock.step_count() == 4);
  REQUIRE(clock.accumulator() == 0.0);
  REQUIRE(clock.alpha() == 0.0);
}

TEST_CASE("reloj: dos medios pasos producen un paso", "[time]") {
  FixedStepClock clock(make_config(0.25, 100, 1000.0));
  REQUIRE(clock.advance(0.125) == 0);
  REQUIRE(clock.alpha() == 0.5);
  REQUIRE(clock.advance(0.125) == 1);
  REQUIRE(clock.accumulator() == 0.0);
}

TEST_CASE("reloj: respeta el maximo de pasos y descarta tiempo", "[time]") {
  FixedStepClock clock(make_config(0.25, 2, 1000.0));
  REQUIRE(clock.advance(1.0) == 2);
  REQUIRE(clock.dropped_seconds() > 0.0);
  REQUIRE(clock.accumulator() < 0.25);
}

TEST_CASE("reloj: el clamp limita el tiempo de pared", "[time]") {
  FixedStepClock clock(make_config(1.0 / 60.0, 4, 0.25));
  const int steps = clock.advance(10.0);
  REQUIRE(steps <= 4);
  REQUIRE(clock.dropped_seconds() >= 9.0);
}

TEST_CASE("reloj: tiempo negativo no avanza", "[time]") {
  FixedStepClock clock(make_config(1.0 / 60.0, 4, 0.25));
  REQUIRE(clock.advance(-1.0) == 0);
  REQUIRE(clock.step_count() == 0);
}

// Regresión: con fixed_dt <= 0 el bucle no avanzaba, pero el descarte y
// `alpha()` dividían por cero y el acumulador quedaba en NaN/infinito.
TEST_CASE("reloj: paso fijo no positivo no avanza ni envenena el estado",
          "[time]") {
  FixedStepClock zero(make_config(0.0, 4, 0.25));
  REQUIRE(zero.advance(1.0) == 0);
  REQUIRE(zero.step_count() == 0);
  REQUIRE(zero.accumulator() == 0.0);
  REQUIRE(zero.alpha() == 0.0);

  FixedStepClock negative(make_config(-1.0 / 60.0, 4, 0.25));
  REQUIRE(negative.advance(1.0) == 0);
  REQUIRE(negative.step_count() == 0);
  REQUIRE(negative.accumulator() == 0.0);
  REQUIRE(negative.alpha() == 0.0);
  REQUIRE(negative.dropped_seconds() == 0.0);
}

TEST_CASE("reloj: independiente del troceado con fracciones exactas",
          "[time]") {
  FixedStepClock per_sixty_fourth(make_config(1.0 / 64.0, 1000, 1000.0));
  for (int i = 0; i < 64; ++i) {
    per_sixty_fourth.advance(1.0 / 64.0);
  }

  FixedStepClock per_eighth(make_config(1.0 / 64.0, 1000, 1000.0));
  for (int i = 0; i < 8; ++i) {
    per_eighth.advance(1.0 / 8.0);
  }

  REQUIRE(per_sixty_fourth.step_count() == 64);
  REQUIRE(per_eighth.step_count() == 64);
  REQUIRE(per_sixty_fourth.accumulator() == per_eighth.accumulator());
}
