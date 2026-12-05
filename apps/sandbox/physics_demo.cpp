#include "physics_demo.hpp"

#include <algorithm>
#include <chrono>
#include <cstddef>
#include <cstdio>
#include <vector>

#include <glm/vec3.hpp>

#include "liberty/physics/physics_world.hpp"

namespace {

using liberty::physics::BodyId;
using liberty::physics::PhysicsWorld;

/// Escenario A: esfera rapida (150 km/h) contra un muro de 5 cm. Con CCD
/// activo la esfera no debe atravesar el plano del muro.
int run_ccd_scenario() {
  constexpr int kRepetitions = 100;
  constexpr int kStepsPerRepetition = 90;
  constexpr float kFixedDt = 1.0f / 60.0f;

  PhysicsWorld world;

  // Suelo con la cara superior en y=0.
  world.add_static_box(glm::vec3(20.0f, 0.5f, 20.0f),
                       glm::vec3(0.0f, -0.5f, 10.0f));
  // Muro de 5 cm de grosor centrado en z=10.
  world.add_static_box(glm::vec3(2.0f, 2.0f, 0.025f),
                       glm::vec3(0.0f, 2.0f, 10.0f));

  const BodyId sphere = world.add_dynamic_sphere(
      0.2f, glm::vec3(0.0f, 1.0f, 0.0f), 5.0f,
      glm::vec3(0.0f, 0.0f, 41.6667f), true);
  world.set_continuous_collision(sphere, true);

  int successes = 0;
  for (int repetition = 0; repetition < kRepetitions; ++repetition) {
    world.set_transform(sphere, glm::vec3(0.0f, 1.0f, 0.0f));
    world.set_linear_velocity(sphere, glm::vec3(0.0f, 0.0f, 41.6667f));
    for (int step = 0; step < kStepsPerRepetition; ++step) {
      world.step(kFixedDt);
    }
    if (world.position(sphere).z < 9.9f) {
      ++successes;
    }
  }

  std::printf("physics: ccd=%d/%d\n", successes, kRepetitions);
  return successes;
}

/// Escenario B: 200 cajas dinamicas sobre un suelo grande, 600 pasos.
/// Mide el coste de cada `step` para obtener percentiles del tiempo de
/// simulacion.
void run_stress_scenario() {
  constexpr int kBoxCount = 200;
  constexpr int kColumns = 20;
  constexpr int kRows = 10;
  constexpr float kBoxHalfExtent = 0.4f;
  constexpr float kBoxMass = 5.0f;
  constexpr int kStepCount = 600;
  constexpr float kFixedDt = 1.0f / 60.0f;

  PhysicsWorld world;

  world.add_static_box(glm::vec3(50.0f, 0.5f, 50.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));

  for (int i = 0; i < kBoxCount; ++i) {
    const float x = (static_cast<float>(i % kColumns) - 10.0f) * 1.0f;
    const float z =
        (static_cast<float>((i / kColumns) % kRows) - 5.0f) * 1.0f;
    const float y = 1.0f + static_cast<float>(i / kColumns) * 0.9f;
    world.add_dynamic_box(glm::vec3(kBoxHalfExtent, kBoxHalfExtent,
                                    kBoxHalfExtent),
                          glm::vec3(x, y, z), kBoxMass);
  }

  // Reserva previa para no asignar memoria dentro del bucle medido.
  std::vector<double> milliseconds;
  milliseconds.reserve(static_cast<std::size_t>(kStepCount));

  for (int step = 0; step < kStepCount; ++step) {
    const auto start = std::chrono::steady_clock::now();
    world.step(kFixedDt);
    const auto end = std::chrono::steady_clock::now();
    const double elapsed_ms =
        std::chrono::duration<double, std::milli>(end - start).count();
    milliseconds.push_back(elapsed_ms);
  }

  const std::size_t size = milliseconds.size();
  double sum = 0.0;
  for (const double value : milliseconds) {
    sum += value;
  }
  const double mean_ms = (size != 0) ? sum / static_cast<double>(size) : 0.0;

  std::sort(milliseconds.begin(), milliseconds.end());
  const std::size_t p50_index = size * 50 / 100;
  const std::size_t p99_index = std::min(size - 1, size * 99 / 100);
  const double p50_ms = milliseconds[p50_index];
  const double p99_ms = milliseconds[p99_index];
  const double max_ms = milliseconds[size - 1];

  std::printf("physics: bodies=200 steps=600 sim_mean_ms=%.3f sim_p50_ms=%.3f\n",
              mean_ms, p50_ms);
  std::printf("physics: sim_p99_ms=%.3f max_ms=%.3f\n", p99_ms, max_ms);
}

}  // namespace

int run_physics_demo() {
  run_ccd_scenario();
  run_stress_scenario();
  return 0;
}
