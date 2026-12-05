#include "camera_stress.hpp"

#include <cstdint>
#include <cstdio>
#include <cstring>

#include <glm/geometric.hpp>
#include <glm/trigonometric.hpp>
#include <glm/vec3.hpp>

#include "liberty/game/follow_camera.hpp"
#include "liberty/physics/physics_world.hpp"

namespace {

constexpr float kStep = 1.0f / 60.0f;
constexpr int kSeconds = 30 * 60;
constexpr int kSteps = kSeconds * 60;
constexpr float kMaxAllowedPenetration = 0.05f;

std::uint64_t hash_float(std::uint64_t hash, float value) {
  std::uint32_t bits = 0;
  std::memcpy(&bits, &value, sizeof(bits));
  hash ^= bits;
  hash *= 1099511628211ull;
  return hash;
}

/// Obstáculos alrededor del recorrido: pilares en dos anillos y un perímetro.
void build_arena(liberty::physics::PhysicsWorld& world) {
  world.add_static_box(glm::vec3(30.0f, 0.5f, 30.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
  world.add_static_box(glm::vec3(30.0f, 3.0f, 0.2f),
                       glm::vec3(0.0f, 3.0f, -30.0f));
  world.add_static_box(glm::vec3(30.0f, 3.0f, 0.2f),
                       glm::vec3(0.0f, 3.0f, 30.0f));
  world.add_static_box(glm::vec3(0.2f, 3.0f, 30.0f),
                       glm::vec3(-30.0f, 3.0f, 0.0f));
  world.add_static_box(glm::vec3(0.2f, 3.0f, 30.0f),
                       glm::vec3(30.0f, 3.0f, 0.0f));

  for (int i = 0; i < 12; ++i) {
    const float angle = static_cast<float>(i) * 0.5235988f;  // pi / 6
    const float radius = (i % 2 == 0) ? 4.0f : 8.0f;
    world.add_static_box(
        glm::vec3(0.6f, 2.0f, 0.6f),
        glm::vec3(radius * std::cos(angle), 2.0f, radius * std::sin(angle)));
  }
}

}  // namespace

int run_camera_stress() {
  liberty::physics::PhysicsWorld world;
  build_arena(world);

  liberty::game::FollowCamera camera(world, 5.0f, 0.3f);

  float max_penetration = 0.0f;
  int violations = 0;
  float min_distance = 5.0f;
  float max_distance = 5.0f;
  std::uint64_t hash = 1469598103934665603ull;

  const double d_step = static_cast<double>(kStep);
  for (int step = 0; step < kSteps; ++step) {
    const double time = static_cast<double>(step) * d_step;
    const float t = static_cast<float>(time);

    // El objetivo recorre un círculo mientras la cámara gira y cambia de
    // elevación, obligándola a pasar junto a los pilares.
    const glm::vec3 target(6.0f * std::cos(t * 0.15f), 1.5f,
                           6.0f * std::sin(t * 0.15f));
    const float yaw = t * 0.9f;
    const float pitch = 0.15f + 0.25f * std::sin(t * 0.4f);

    camera.update(target, yaw, pitch, kStep);
    const liberty::game::CameraPose pose = camera.pose();
    const glm::vec3 offset = pose.position - pose.target;
    const float distance = glm::length(offset);

    min_distance = distance < min_distance ? distance : min_distance;
    max_distance = distance > max_distance ? distance : max_distance;

    if (distance > 0.0001f) {
      const glm::vec3 direction = offset / distance;
      const auto hit = world.raycast(pose.target, direction, distance);
      if (hit.has_value()) {
        const float hit_distance = hit->fraction * distance;
        const float penetration = distance - hit_distance;
        if (penetration > max_penetration) {
          max_penetration = penetration;
        }
        if (penetration > kMaxAllowedPenetration) {
          ++violations;
        }
      }
    }

    // Hash de posición cuantizada a 0,1 mm para comparar ejecuciones.
    hash = hash_float(hash, pose.position.x);
    hash = hash_float(hash, pose.position.y);
    hash = hash_float(hash, pose.position.z);
  }

  std::printf(
      "camera-stress: seconds=%d steps=%d max_penetration=%.4fm "
      "violations=%d distance=[%.3f,%.3f] hash=%016llx\n",
      kSeconds, kSteps, static_cast<double>(max_penetration), violations,
      static_cast<double>(min_distance), static_cast<double>(max_distance),
      static_cast<unsigned long long>(hash));
  return violations == 0 ? 0 : 3;
}
