#include "scene_demo.hpp"

#include <SDL3/SDL.h>

#include <cmath>
#include <cstddef>
#include <cstdint>
#include <cstdio>

#include <glm/gtc/quaternion.hpp>
#include <glm/vec3.hpp>

#include "liberty/core/frame_clock.hpp"
#include "liberty/core/profile.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

using liberty::physics::BodyId;
using liberty::physics::PhysicsWorld;

// Vista cenital: X a la derecha, Z hacia abajo en pantalla. Una unidad de
// mundo equivale a 30 px y el centro logico de la ventana es (640, 360).
constexpr float kPixelsPerMeter = 30.0f;
constexpr float kScreenCenterX = 640.0f;
constexpr float kScreenCenterZ = 360.0f;

constexpr float kHalfExtent = 0.5f;
constexpr float kBoxMass = 5.0f;
constexpr float kSphereRadius = 0.4f;

constexpr Uint8 kBackgroundR = static_cast<Uint8>(18);
constexpr Uint8 kBackgroundG = static_cast<Uint8>(20);
constexpr Uint8 kBackgroundB = static_cast<Uint8>(24);

constexpr Uint8 kGridR = static_cast<Uint8>(40);
constexpr Uint8 kGridG = static_cast<Uint8>(44);
constexpr Uint8 kGridB = static_cast<Uint8>(52);

constexpr Uint8 kWallR = static_cast<Uint8>(150);
constexpr Uint8 kWallG = static_cast<Uint8>(150);
constexpr Uint8 kWallB = static_cast<Uint8>(160);

constexpr Uint8 kBoxR = static_cast<Uint8>(220);
constexpr Uint8 kBoxG = static_cast<Uint8>(140);
constexpr Uint8 kBoxB = static_cast<Uint8>(60);

constexpr Uint8 kSphereR = static_cast<Uint8>(80);
constexpr Uint8 kSphereG = static_cast<Uint8>(170);
constexpr Uint8 kSphereB = static_cast<Uint8>(220);

float to_screen_x(float world_x) {
  return kScreenCenterX + world_x * kPixelsPerMeter;
}

float to_screen_y(float world_z) {
  return kScreenCenterZ + world_z * kPixelsPerMeter;
}

/// Rejilla del suelo: lineas cada 2 m cubriendo de -12 a +12 m.
void draw_ground_grid(SDL_Renderer* renderer) {
  SDL_SetRenderDrawColor(renderer, kGridR, kGridG, kGridB,
                         static_cast<Uint8>(255));
  constexpr int kGridLimitMeters = 12;
  constexpr int kGridStepMeters = 2;
  const float limit_meters = static_cast<float>(kGridLimitMeters);
  for (int meters = -kGridLimitMeters; meters <= kGridLimitMeters;
       meters += kGridStepMeters) {
    const float offset = static_cast<float>(meters) * kPixelsPerMeter;
    // Lineas paralelas a Z: verticales en pantalla.
    SDL_RenderLine(renderer, kScreenCenterX + offset,
                   to_screen_y(-limit_meters), kScreenCenterX + offset,
                   to_screen_y(limit_meters));
    // Lineas paralelas a X: horizontales en pantalla.
    SDL_RenderLine(renderer, to_screen_x(-limit_meters),
                   kScreenCenterZ + offset, to_screen_x(limit_meters),
                   kScreenCenterZ + offset);
  }
}

/// Pared estatica proyectada como rectangulo relleno sin rotar.
void draw_wall(SDL_Renderer* renderer, const glm::vec3& center) {
  SDL_SetRenderDrawColor(renderer, kWallR, kWallG, kWallB,
                         static_cast<Uint8>(255));
  constexpr float kHalfLength = 4.0f;
  constexpr float kHalfThickness = 0.1f;
  SDL_FRect rect{};
  rect.w = 2.0f * kHalfLength * kPixelsPerMeter;
  rect.h = 2.0f * kHalfThickness * kPixelsPerMeter;
  rect.x = to_screen_x(center.x) - rect.w * 0.5f;
  rect.y = to_screen_y(center.z) - rect.h * 0.5f;
  SDL_RenderFillRect(renderer, &rect);
}

/// Yaw (giro alrededor de +Y) extraido del cuaternion del cuerpo.
float yaw_from_rotation(const glm::quat& rotation) {
  const float w = rotation.w;
  const float x = rotation.x;
  const float y = rotation.y;
  const float z = rotation.z;
  return std::atan2(2.0f * (w * y + x * z), 1.0f - 2.0f * (y * y + z * z));
}

/// Caja proyectada como cuadrilatero rotado mediante SDL_RenderGeometry,
/// porque SDL no rota primitivas rellenas.
void draw_box(SDL_Renderer* renderer, const glm::vec3& center,
              const glm::quat& rotation, float half_extent) {
  const float yaw = yaw_from_rotation(rotation);
  const float cos_yaw = std::cos(yaw);
  const float sin_yaw = std::sin(yaw);

  // Esquinas en el plano XZ local, en metros, respecto al centro del cuerpo.
  const float corners[4][2] = {{-half_extent, -half_extent},
                               {half_extent, -half_extent},
                               {half_extent, half_extent},
                               {-half_extent, half_extent}};

  SDL_Vertex vertices[4]{};
  for (int corner = 0; corner < 4; ++corner) {
    const float local_x = corners[corner][0];
    const float local_z = corners[corner][1];
    // Rotacion alrededor de +Y (misma convencion que yaw_from_rotation).
    const float rotated_x = local_x * cos_yaw + local_z * sin_yaw;
    const float rotated_z = -local_x * sin_yaw + local_z * cos_yaw;
    vertices[corner].position.x = to_screen_x(center.x + rotated_x);
    vertices[corner].position.y = to_screen_y(center.z + rotated_z);
    vertices[corner].color.r = static_cast<float>(kBoxR) / 255.0f;
    vertices[corner].color.g = static_cast<float>(kBoxG) / 255.0f;
    vertices[corner].color.b = static_cast<float>(kBoxB) / 255.0f;
    vertices[corner].color.a = 1.0f;
    vertices[corner].tex_coord.x = 0.0f;
    vertices[corner].tex_coord.y = 0.0f;
  }

  const int indices[6] = {0, 1, 2, 0, 2, 3};
  SDL_RenderGeometry(renderer, nullptr, vertices, 4, indices, 6);
}

/// Esfera aproximada con franjas horizontales (SDL no dibuja circulos).
void draw_sphere(SDL_Renderer* renderer, const glm::vec3& center,
                 float radius_meters) {
  SDL_SetRenderDrawColor(renderer, kSphereR, kSphereG, kSphereB,
                         static_cast<Uint8>(255));
  const float center_x = to_screen_x(center.x);
  const float center_y = to_screen_y(center.z);
  const int radius_px = static_cast<int>(radius_meters * kPixelsPerMeter);
  const float radius_px_f = static_cast<float>(radius_px);
  for (int dy = -radius_px; dy <= radius_px; ++dy) {
    const float dy_f = static_cast<float>(dy);
    const float remaining = radius_px_f * radius_px_f - dy_f * dy_f;
    // Medio ancho del circulo en esta fila; +0.5 px evita filas vacias en los
    // extremos superior e inferior.
    const float half_width = std::sqrt(remaining) + 0.5f;
    SDL_RenderLine(renderer, center_x - half_width, center_y + dy_f,
                   center_x + half_width, center_y + dy_f);
  }
}

}  // namespace

int run_scene_demo(int auto_close_seconds) {
  if (!SDL_Init(SDL_INIT_VIDEO)) {
    std::fprintf(stderr, "SDL_Init failed: %s\n", SDL_GetError());
    return 1;
  }

  SDL_Window* window = nullptr;
  SDL_Renderer* renderer = nullptr;
  if (!SDL_CreateWindowAndRenderer("LIBERTY - P1 Scene", 1280, 720,
                                   SDL_WINDOW_RESIZABLE, &window, &renderer)) {
    std::fprintf(stderr, "SDL_CreateWindowAndRenderer failed: %s\n",
                 SDL_GetError());
    SDL_Quit();
    return 1;
  }

  // Mantiene el sistema de coordenadas 1280x720 aunque la ventana se redimensione.
  (void)SDL_SetRenderLogicalPresentation(
      renderer, 1280, 720, SDL_LOGICAL_PRESENTATION_LETTERBOX);

  PhysicsWorld world;

  // Suelo: cara superior en y = 0.
  world.add_static_box(glm::vec3(20.0f, 0.5f, 20.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
  const BodyId wall = world.add_static_box(glm::vec3(4.0f, 2.0f, 0.1f),
                                           glm::vec3(0.0f, 2.0f, 8.0f));

  constexpr int kBoxCount = 10;
  BodyId boxes[kBoxCount]{};
  for (int i = 0; i < kBoxCount; ++i) {
    const float x = -3.0f + static_cast<float>(i % 5) * 1.5f;
    const float z = -2.0f + static_cast<float>(i / 5) * 1.5f;
    const float y = 1.5f + static_cast<float>(i) * 0.35f;
    boxes[i] = world.add_dynamic_box(
        glm::vec3(kHalfExtent, kHalfExtent, kHalfExtent),
        glm::vec3(x, y, z), kBoxMass);
  }

  const BodyId sphere = world.add_dynamic_sphere(
      kSphereRadius, glm::vec3(0.0f, 6.0f, -4.0f), kBoxMass, glm::vec3(0.0f),
      false);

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

  while (running) {
    SDL_Event event;
    while (SDL_PollEvent(&event)) {
      if (event.type == SDL_EVENT_QUIT) {
        running = false;
      } else if (event.type == SDL_EVENT_KEY_DOWN &&
                 event.key.key == SDLK_ESCAPE) {
        running = false;
      }
    }

    const std::uint64_t now = SDL_GetPerformanceCounter();
    const double elapsed =
        frequency > 0
            ? static_cast<double>(now - previous) /
                  static_cast<double>(frequency)
            : 0.0;
    previous = now;

    {
      LIBERTY_ZONE_SCOPED("scene step");
      const int steps = clock.advance(elapsed);
      const float fixed_dt = static_cast<float>(clock.config().fixed_dt);
      for (int step = 0; step < steps; ++step) {
        world.step(fixed_dt);
      }
    }

    SDL_SetRenderDrawColor(renderer, kBackgroundR, kBackgroundG, kBackgroundB,
                           static_cast<Uint8>(255));
    SDL_RenderClear(renderer);
    draw_ground_grid(renderer);
    draw_wall(renderer, world.position(wall));
    for (int i = 0; i < kBoxCount; ++i) {
      draw_box(renderer, world.position(boxes[i]), world.rotation(boxes[i]),
               kHalfExtent);
    }
    draw_sphere(renderer, world.position(sphere), kSphereRadius);
    SDL_RenderPresent(renderer);

    LIBERTY_FRAME_MARK();

    ++frames;
    if (now - stats_timer >= frequency) {
      const double fps = static_cast<double>(frames) *
                         static_cast<double>(frequency) /
                         static_cast<double>(now - stats_timer);
      std::printf("scene: fps=%.2f bodies=%zu steps=%llu\n", fps,
                  world.body_count(),
                  static_cast<unsigned long long>(clock.step_count()));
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
