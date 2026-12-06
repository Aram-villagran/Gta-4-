#include <SDL3/SDL.h>

#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <vector>

#include "liberty/core/allocation_counter.hpp"
#include "liberty/core/event_bus.hpp"
#include "liberty/core/frame_clock.hpp"
#include "liberty/core/job_system.hpp"
#include "liberty/core/profile.hpp"

#include "block01_demo.hpp"
#include "camera_stress.hpp"
#include "lane_demo.hpp"
#include "physics_demo.hpp"
#include "scene_demo.hpp"
#include "signal_demo.hpp"
#include "traffic_demo.hpp"
#include "vehicle_demo.hpp"

namespace {

struct StepEvent {
  std::uint64_t step = 0;
};

std::uint64_t hash_bytes(const void* data, std::size_t size) {
  const auto* bytes = static_cast<const unsigned char*>(data);
  std::uint64_t hash = 1469598103934665603ull;
  for (std::size_t i = 0; i < size; ++i) {
    hash ^= bytes[i];
    hash *= 1099511628211ull;
  }
  return hash;
}

/// Modo sin ventana: valida bucle determinista y jobs sin depender de vídeo.
int run_headless(int seconds) {
  liberty::core::JobSystem jobs(0);
  liberty::core::FixedStepClock clock;
  liberty::core::EventBus events;

  constexpr std::size_t particle_count = 4096;
  std::vector<std::uint32_t> state(particle_count);
  std::uint32_t seed = 0x12345678u;
  for (auto& value : state) {
    value = seed;
    seed = seed * 1664525u + 1013904223u;
  }

  std::uint64_t dispatched = 0;
  events.subscribe<StepEvent>(
      [&dispatched](const StepEvent&) { ++dispatched; });

  // Calentamiento fuera de la medición: fuerza la inicialización perezosa del
  // id de tipo y la capacidad de la cola antes de comprobar que el paso de
  // simulación no asigna memoria.
  events.reserve_pending(64);
  events.publish(StepEvent{0});
  events.dispatch();
  dispatched = 0;

  const int total_steps = seconds * 60;
  const double dt = clock.config().fixed_dt;

  liberty::core::AllocationProbe allocation_probe;
  for (int frame = 0; frame < total_steps; ++frame) {
    const int steps = clock.advance(dt);
    for (int step = 0; step < steps; ++step) {
      jobs.parallel_for(
          particle_count, 256,
          [&state](std::size_t begin, std::size_t end) {
            for (std::size_t i = begin; i < end; ++i) {
              state[i] = state[i] * 1664525u + 1013904223u;
            }
          });
      events.publish(StepEvent{clock.step_count()});
    }
    events.dispatch();
  }

  const liberty::core::AllocationCounters allocations =
      allocation_probe.delta();
  const std::uint64_t hash =
      hash_bytes(state.data(), state.size() * sizeof(std::uint32_t));
  std::printf(
      "headless: steps=%llu dispatched=%llu hash=%016llx workers=%u "
      "sim_allocs=%llu sim_frees=%llu\n",
      static_cast<unsigned long long>(clock.step_count()),
      static_cast<unsigned long long>(dispatched),
      static_cast<unsigned long long>(hash), jobs.worker_count(),
      static_cast<unsigned long long>(allocations.allocations),
      static_cast<unsigned long long>(allocations.deallocations));
  if (allocations.allocations != 0) {
    std::fprintf(stderr,
                 "FAIL: el paso de simulacion realizo %llu asignaciones\n",
                 static_cast<unsigned long long>(allocations.allocations));
    return 2;
  }
  return 0;
}

/// Modo ventana: bucle principal real con SDL3, sin simulación de juego.
/// `auto_close_seconds > 0` cierra solo (útil para capturas de Tracy).
int run_window(int auto_close_seconds) {
  if (!SDL_Init(SDL_INIT_VIDEO)) {
    std::fprintf(stderr, "SDL_Init failed: %s\n", SDL_GetError());
    return 1;
  }

  SDL_Window* window = nullptr;
  SDL_Renderer* renderer = nullptr;
  if (!SDL_CreateWindowAndRenderer("LIBERTY - Sandbox", 1280, 720,
                                   SDL_WINDOW_RESIZABLE, &window,
                                   &renderer)) {
    std::fprintf(stderr, "SDL_CreateWindowAndRenderer failed: %s\n",
                 SDL_GetError());
    SDL_Quit();
    return 1;
  }

  liberty::core::FixedStepClock clock;
  liberty::core::EventBus events;
  liberty::core::JobSystem jobs(0);
  constexpr std::size_t particle_count = 4096;
  std::vector<std::uint32_t> state(particle_count);
  std::uint32_t seed = 0x12345678u;
  for (auto& value : state) {
    value = seed;
    seed = seed * 1664525u + 1013904223u;
  }

  std::uint64_t tick = 0;
  std::uint64_t dispatched = 0;
  events.subscribe<StepEvent>(
      [&dispatched](const StepEvent&) { ++dispatched; });
  events.reserve_pending(64);

  const std::uint64_t frequency = SDL_GetPerformanceFrequency();
  std::uint64_t previous = SDL_GetPerformanceCounter();
  std::uint64_t stats_timer = previous;
  const std::uint64_t deadline =
      auto_close_seconds > 0
          ? previous + static_cast<std::uint64_t>(auto_close_seconds) *
                           frequency
          : 0;
  int frames = 0;
  bool running = true;

  while (running) {
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
      if (event.type == SDL_EVENT_QUIT) {
        running = false;
      }
    }

    const std::uint64_t now = SDL_GetPerformanceCounter();
    const double elapsed =
        static_cast<double>(now - previous) / static_cast<double>(frequency);
    previous = now;

    {
      LIBERTY_ZONE_SCOPED("frame update");
      const int steps = clock.advance(elapsed);
      for (int step = 0; step < steps; ++step) {
        jobs.parallel_for(
            particle_count, 256,
            [&state](std::size_t begin, std::size_t end) {
              for (std::size_t i = begin; i < end; ++i) {
                state[i] = state[i] * 1664525u + 1013904223u;
              }
            });
        ++tick;
        if (tick % 60 == 0) {
          events.publish(StepEvent{tick});
        }
      }
      events.dispatch();
    }

    // El color depende del alpha de interpolación: visualiza el desacople
    // entre simulación fija y render variable.
    const int shade = 20 + static_cast<int>(clock.alpha() * 40.0);
    SDL_SetRenderDrawColor(renderer, static_cast<Uint8>(shade), 22, 28, 255);
    SDL_RenderClear(renderer);
    SDL_RenderPresent(renderer);

    LIBERTY_FRAME_MARK();

    ++frames;
    if (now - stats_timer >= frequency) {
      const double fps = static_cast<double>(frames) *
                         static_cast<double>(frequency) /
                         static_cast<double>(now - stats_timer);
      std::printf(
          "fps=%.2f ticks=%llu dispatched=%llu alpha=%.2f dropped=%.3fs\n",
          fps, static_cast<unsigned long long>(tick),
          static_cast<unsigned long long>(dispatched), clock.alpha(),
          clock.dropped_seconds());
      stats_timer = now;
      frames = 0;
    }
    if (deadline != 0 && now >= deadline) {
      running = false;
    }
  }

  SDL_DestroyRenderer(renderer);
  SDL_DestroyWindow(window);
  SDL_Quit();
  return 0;
}

}  // namespace

int main(int argc, char** argv) {
  int headless_seconds = 0;
  int window_seconds = 0;
  bool physics_demo = false;
  bool scene_demo = false;
  bool camera_stress = false;
  bool vehicle_demo = false;
  bool vehicle_damage_demo = false;
  bool block01_metrics = false;
  bool block01_demo = false;
  bool lane_metrics = false;
  bool traffic_metrics = false;
  bool signal_metrics = false;
  for (int i = 1; i < argc; ++i) {
    if (std::strcmp(argv[i], "--physics") == 0) {
      physics_demo = true;
    } else if (std::strcmp(argv[i], "--scene") == 0) {
      scene_demo = true;
    } else if (std::strcmp(argv[i], "--camera-stress") == 0) {
      camera_stress = true;
    } else if (std::strcmp(argv[i], "--vehicle") == 0) {
      vehicle_demo = true;
    } else if (std::strcmp(argv[i], "--vehicle-damage") == 0) {
      vehicle_damage_demo = true;
    } else if (std::strcmp(argv[i], "--block01") == 0) {
      block01_demo = true;
    } else if (std::strcmp(argv[i], "--block01-metrics") == 0) {
      block01_metrics = true;
    } else if (std::strcmp(argv[i], "--lane-metrics") == 0) {
      lane_metrics = true;
    } else if (std::strcmp(argv[i], "--traffic-metrics") == 0) {
      traffic_metrics = true;
    } else if (std::strcmp(argv[i], "--signal-metrics") == 0) {
      signal_metrics = true;
    } else if (std::strcmp(argv[i], "--headless") == 0) {
      headless_seconds = (i + 1 < argc) ? std::atoi(argv[++i]) : 10;
      if (headless_seconds <= 0) {
        headless_seconds = 10;
      }
    } else if (std::strcmp(argv[i], "--window-seconds") == 0) {
      window_seconds = (i + 1 < argc) ? std::atoi(argv[++i]) : 5;
      if (window_seconds <= 0) {
        window_seconds = 5;
      }
    }
  }
  if (block01_metrics) {
    return run_block01_metrics();
  }
  if (lane_metrics) {
    return run_lane_metrics();
  }
  if (traffic_metrics) {
    return run_traffic_metrics();
  }
  if (signal_metrics) {
    return run_signal_metrics();
  }
  if (block01_demo) {
    return run_block01_demo(window_seconds);
  }
  if (vehicle_damage_demo) {
    return run_vehicle_damage_demo();
  }
  if (vehicle_demo) {
    return run_vehicle_demo();
  }
  if (camera_stress) {
    return run_camera_stress();
  }
  if (scene_demo) {
    return run_scene_demo(window_seconds);
  }
  if (physics_demo) {
    return run_physics_demo();
  }
  if (headless_seconds > 0) {
    return run_headless(headless_seconds);
  }
  return run_window(window_seconds);
}
