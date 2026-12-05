#include "block01_demo.hpp"

#include <SDL3/SDL.h>

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <limits>

#include <glm/geometric.hpp>
#include <glm/vec2.hpp>
#include <glm/vec3.hpp>

#include "liberty/core/allocation_counter.hpp"
#include "liberty/core/frame_clock.hpp"
#include "liberty/core/profile.hpp"
#include "liberty/game/block01.hpp"

namespace {

using liberty::game::Block01;
using liberty::game::BlockBoxKind;
using liberty::game::CameraPose;
using liberty::game::PlayerInput;
using liberty::game::VehicleInput;

constexpr float kStep = 1.0f / 60.0f;

// Vista cenital con el sujeto activo (coche o jugador) en el centro logico.
constexpr float kPixelsPerMeter = 18.0f;
constexpr float kScreenCenterX = 640.0f;
constexpr float kScreenCenterY = 360.0f;

constexpr Uint8 kBackgroundR = 16;
constexpr Uint8 kBackgroundG = 18;
constexpr Uint8 kBackgroundB = 22;

constexpr Uint8 kRoadR = 62;
constexpr Uint8 kRoadG = 64;
constexpr Uint8 kRoadB = 70;

constexpr Uint8 kSidewalkR = 138;
constexpr Uint8 kSidewalkG = 138;
constexpr Uint8 kSidewalkB = 132;

constexpr Uint8 kBuildingR = 46;
constexpr Uint8 kBuildingG = 52;
constexpr Uint8 kBuildingB = 74;

constexpr Uint8 kGroundR = 34;
constexpr Uint8 kGroundG = 36;
constexpr Uint8 kGroundB = 40;

struct View {
  float center_x = 0.0f;
  float center_z = 0.0f;
};

float to_screen_x(const View& view, float world_x) {
  return kScreenCenterX + (world_x - view.center_x) * kPixelsPerMeter;
}

float to_screen_y(const View& view, float world_z) {
  return kScreenCenterY + (world_z - view.center_z) * kPixelsPerMeter;
}

/// Rectangulo relleno en el plano XZ, opcionalmente girado alrededor de +Y.
void draw_rect(SDL_Renderer* renderer, const View& view, float center_x,
               float center_z, float yaw, float half_x, float half_z, Uint8 r,
               Uint8 g, Uint8 b) {
  const float cos_yaw = std::cos(yaw);
  const float sin_yaw = std::sin(yaw);
  const float corners[4][2] = {{-half_x, -half_z},
                               {half_x, -half_z},
                               {half_x, half_z},
                               {-half_x, half_z}};

  SDL_Vertex vertices[4]{};
  for (int corner = 0; corner < 4; ++corner) {
    const float local_x = corners[corner][0];
    const float local_z = corners[corner][1];
    const float rotated_x = local_x * cos_yaw + local_z * sin_yaw;
    const float rotated_z = -local_x * sin_yaw + local_z * cos_yaw;
    vertices[corner].position.x = to_screen_x(view, center_x + rotated_x);
    vertices[corner].position.y = to_screen_y(view, center_z + rotated_z);
    vertices[corner].color.r = static_cast<float>(r) / 255.0f;
    vertices[corner].color.g = static_cast<float>(g) / 255.0f;
    vertices[corner].color.b = static_cast<float>(b) / 255.0f;
    vertices[corner].color.a = 1.0f;
    vertices[corner].tex_coord.x = 0.0f;
    vertices[corner].tex_coord.y = 0.0f;
  }

  const int indices[6] = {0, 1, 2, 0, 2, 3};
  SDL_RenderGeometry(renderer, nullptr, vertices, 4, indices, 6);
}

/// Disco aproximado con franjas horizontales (SDL no dibuja circulos).
void draw_disc(SDL_Renderer* renderer, const View& view, float world_x,
               float world_z, float radius_meters, Uint8 r, Uint8 g, Uint8 b) {
  SDL_SetRenderDrawColor(renderer, r, g, b, static_cast<Uint8>(255));
  const float center_x = to_screen_x(view, world_x);
  const float center_y = to_screen_y(view, world_z);
  const int radius_px = std::max(
      2, static_cast<int>(radius_meters * kPixelsPerMeter));
  const float radius_px_f = static_cast<float>(radius_px);
  for (int dy = -radius_px; dy <= radius_px; ++dy) {
    const float dy_f = static_cast<float>(dy);
    const float half_width = std::sqrt(std::max(
        0.0f, radius_px_f * radius_px_f - dy_f * dy_f)) + 0.5f;
    SDL_RenderLine(renderer, center_x - half_width, center_y + dy_f,
                   center_x + half_width, center_y + dy_f);
  }
}

void box_color(BlockBoxKind kind, Uint8& r, Uint8& g, Uint8& b) {
  switch (kind) {
    case BlockBoxKind::road:
      r = kRoadR, g = kRoadG, b = kRoadB;
      break;
    case BlockBoxKind::sidewalk:
      r = kSidewalkR, g = kSidewalkG, b = kSidewalkB;
      break;
    case BlockBoxKind::building:
      r = kBuildingR, g = kBuildingG, b = kBuildingB;
      break;
    case BlockBoxKind::ground:
      r = kGroundR, g = kGroundG, b = kGroundB;
      break;
  }
}

/// Direccion de la camara hacia su objetivo, dibujada como una linea.
void draw_camera(SDL_Renderer* renderer, const View& view,
                 const CameraPose& pose) {
  SDL_SetRenderDrawColor(renderer, 90, 200, 230, static_cast<Uint8>(255));
  SDL_RenderLine(renderer, to_screen_x(view, pose.position.x),
                 to_screen_y(view, pose.position.z),
                 to_screen_x(view, pose.target.x),
                 to_screen_y(view, pose.target.z));
  draw_disc(renderer, view, pose.position.x, pose.position.z, 0.25f, 90, 200,
            230);
}

void draw_block(SDL_Renderer* renderer, const View& view, const Block01& block) {
  for (const auto& box : block.static_boxes()) {
    const glm::vec3 center = block.world().position(box.body);
    Uint8 r = 0;
    Uint8 g = 0;
    Uint8 b = 0;
    box_color(box.kind, r, g, b);
    draw_rect(renderer, view, center.x, center.z, 0.0f, box.half_extent.x,
              box.half_extent.z, r, g, b);
  }

  // Linea discontinua del eje de la calzada cada 4 m.
  SDL_SetRenderDrawColor(renderer, 200, 200, 190, static_cast<Uint8>(255));
  for (float z = -30.0f; z < 30.0f; z += 4.0f) {
    SDL_RenderLine(renderer, to_screen_x(view, 0.0f), to_screen_y(view, z),
                   to_screen_x(view, 0.0f), to_screen_y(view, z + 2.0f));
  }
}

}  // namespace

int run_block01_demo(int auto_close_seconds) {
  if (!SDL_Init(SDL_INIT_VIDEO)) {
    std::fprintf(stderr, "SDL_Init failed: %s\n", SDL_GetError());
    return 1;
  }

  SDL_Window* window = nullptr;
  SDL_Renderer* renderer = nullptr;
  if (!SDL_CreateWindowAndRenderer("LIBERTY - Block 01", 1280, 720,
                                   SDL_WINDOW_RESIZABLE, &window, &renderer)) {
    std::fprintf(stderr, "SDL_CreateWindowAndRenderer failed: %s\n",
                 SDL_GetError());
    SDL_Quit();
    return 1;
  }
  (void)SDL_SetRenderLogicalPresentation(
      renderer, 1280, 720, SDL_LOGICAL_PRESENTATION_LETTERBOX);

  Block01 block;
  liberty::core::FixedStepClock clock;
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
  bool toggle = false;

  while (running) {
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
      if (event.type == SDL_EVENT_QUIT) {
        running = false;
      } else if (event.type == SDL_EVENT_KEY_DOWN) {
        if (event.key.key == SDLK_ESCAPE) {
          running = false;
        } else if (event.key.key == SDLK_E) {
          toggle = true;
        }
      }
    }

    const bool* keys = SDL_GetKeyboardState(nullptr);
    const float right =
        (keys[SDL_SCANCODE_D] || keys[SDL_SCANCODE_RIGHT] ? 1.0f : 0.0f);
    const float left =
        (keys[SDL_SCANCODE_A] || keys[SDL_SCANCODE_LEFT] ? 1.0f : 0.0f);
    const float forward =
        (keys[SDL_SCANCODE_W] || keys[SDL_SCANCODE_UP] ? 1.0f : 0.0f);
    const float backward =
        (keys[SDL_SCANCODE_S] || keys[SDL_SCANCODE_DOWN] ? 1.0f : 0.0f);

    PlayerInput on_foot{};
    on_foot.move = glm::vec2(right - left, forward - backward);

    VehicleInput driving{};
    if (forward > 0.0f) {
      driving.throttle = 1.0f;
    }
    if (backward > 0.0f) {
      driving.brake = 1.0f;
    }
    driving.steer = right - left;

    const std::uint64_t now = SDL_GetPerformanceCounter();
    const double elapsed =
        frequency > 0
            ? static_cast<double>(now - previous) /
                  static_cast<double>(frequency)
            : 0.0;
    previous = now;

    {
      LIBERTY_ZONE_SCOPED("block01 step");
      const int steps = clock.advance(elapsed);
      for (int step = 0; step < steps; ++step) {
        block.update(on_foot, driving, toggle, kStep);
        toggle = false;
      }
    }

    const View view{block.driving() ? block.vehicle().position().x
                                    : block.player().position().x,
                    block.driving() ? block.vehicle().position().z
                                    : block.player().position().z};

    SDL_SetRenderDrawColor(renderer, kBackgroundR, kBackgroundG, kBackgroundB,
                           static_cast<Uint8>(255));
    SDL_RenderClear(renderer);
    draw_block(renderer, view, block);

    const glm::vec3 car = block.vehicle().position();
    const glm::vec3 ped_crossing = block.crossing_pedestrian().position();
    const glm::vec3 ped_sidewalk = block.sidewalk_pedestrian().position();

    // El coche se enrojece con el dano acumulado medio.
    const float worst = block.vehicle().damage().total();
    draw_rect(renderer, view, car.x, car.z, block.vehicle().heading(), 0.9f,
              2.0f, static_cast<Uint8>(230.0f - 60.0f * worst),
              static_cast<Uint8>(190.0f - 150.0f * worst),
              static_cast<Uint8>(70.0f - 40.0f * worst));

    if (!block.driving()) {
      const glm::vec3 player = block.player().position();
      draw_disc(renderer, view, player.x, player.z, 0.35f, 110, 220, 130);
    }
    draw_disc(renderer, view, ped_crossing.x, ped_crossing.z, 0.35f,
              block.crossing_pedestrian().yielding() ? 240 : 235,
              block.crossing_pedestrian().yielding() ? 70 : 150, 70);
    draw_disc(renderer, view, ped_sidewalk.x, ped_sidewalk.z, 0.35f, 225, 205,
              90);
    draw_camera(renderer, view, block.camera_pose());

    SDL_RenderPresent(renderer);
    LIBERTY_FRAME_MARK();

    ++frames;
    if (now - stats_timer >= frequency) {
      const double fps = static_cast<double>(frames) *
                         static_cast<double>(frequency) /
                         static_cast<double>(now - stats_timer);
      std::printf(
          "block01: fps=%.2f modo=%s velocidad=%.1fkm/h peaton=%s "
          "danio(front=%.2f engine=%.2f)\n",
          fps, block.driving() ? "coche" : "a pie",
          block.vehicle().speed_kmh(),
          block.crossing_pedestrian().yielding() ? "cede" : "cruza",
          block.vehicle().damage().total(),
          block.vehicle().damage().zone(liberty::game::DamageZone::engine));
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

int run_block01_metrics() {
  Block01 block;
  const PlayerInput idle_foot{};
  const VehicleInput idle_car{};

  for (int i = 0; i < 60; ++i) {
    block.update(idle_foot, idle_car, false, kStep);
  }
  if (!block.interaction().can_enter()) {
    std::fprintf(stderr, "block01: el jugador no puede entrar al coche\n");
    return 2;
  }
  block.update(idle_foot, idle_car, true, kStep);
  if (!block.driving()) {
    std::fprintf(stderr, "block01: la entrada al coche fallo\n");
    return 2;
  }

  // Las fases de conduccion y salida no deben asignar memoria.
  const liberty::core::AllocationProbe allocation_probe;

  // Acelera hasta pasar el cruce del peaton en z = 6, midiendo el 0-50 km/h,
  // la distancia minima al peaton y si este cede el paso.
  VehicleInput throttle{};
  throttle.throttle = 1.0f;
  float min_gap = std::numeric_limits<float>::max();
  bool pedestrian_yielded = false;
  bool reached_50 = false;
  float accel_seconds = 0.0f;
  int drive_steps = 0;
  int probed_steps = 0;
  for (; drive_steps < 900 && block.vehicle().position().z < 14.0f;
       ++drive_steps, ++probed_steps) {
    block.update(idle_foot, throttle, false, kStep);
    if (!reached_50 && block.vehicle().speed_kmh() >= 50.0f) {
      reached_50 = true;
      accel_seconds = static_cast<float>(drive_steps) * kStep;
    }
    const glm::vec3 delta =
        block.crossing_pedestrian().position() - block.vehicle().position();
    min_gap = std::min(min_gap, glm::length(glm::vec2(delta.x, delta.z)));
    pedestrian_yielded =
        pedestrian_yielded || block.crossing_pedestrian().yielding();
  }

  // Freno hasta parar y salida del coche.
  VehicleInput brake{};
  brake.brake = 1.0f;
  for (int i = 0; i < 600 && std::abs(block.vehicle().speed_kmh()) > 1.0f;
       ++i) {
    block.update(idle_foot, brake, false, kStep);
    ++probed_steps;
  }
  const float stop_speed = block.vehicle().speed_kmh();
  block.update(idle_foot, idle_car, true, kStep);
  ++probed_steps;
  if (block.driving()) {
    std::fprintf(stderr, "block01: la salida del coche fallo\n");
    return 2;
  }
  const glm::vec3 door = block.interaction().door_position();
  const glm::vec3 player = block.player().position();
  const float exit_error =
      glm::length(glm::vec2(player.x - door.x, player.z - door.z));

  const liberty::core::AllocationCounters allocations =
      allocation_probe.delta();
  std::printf("block01: 0-50 km/h=%.2fs paso_peaton=%.2fm peaton_cedio=%s\n",
              accel_seconds, min_gap, pedestrian_yielded ? "si" : "no");
  std::printf("block01: frenada_final=%.1fkm/h error_salida=%.3fm\n",
              stop_speed, exit_error);
  std::printf("block01: pasos=%d allocs=%llu frees=%llu\n", probed_steps,
              static_cast<unsigned long long>(allocations.allocations),
              static_cast<unsigned long long>(allocations.deallocations));

  const bool ok = reached_50 && accel_seconds < 6.0f && min_gap > 1.0f &&
                  pedestrian_yielded && std::abs(stop_speed) <= 1.0f &&
                  exit_error < 0.02f;
  if (!ok) {
    std::fprintf(stderr, "block01: metricas fuera de umbral\n");
    return 2;
  }
  return 0;
}
