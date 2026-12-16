#pragma once

#include <cstddef>
#include <cstdint>
#include <memory>
#include <optional>

#include <glm/gtc/quaternion.hpp>
#include <glm/vec3.hpp>

namespace liberty::physics {

inline const glm::quat kIdentity{1.0f, 0.0f, 0.0f, 0.0f};

/// Identificador opaco de cuerpo. La capa de juego no ve tipos de Jolt.
struct BodyId {
  std::uint32_t value = 0xFFFFFFFFu;

  [[nodiscard]] bool valid() const noexcept { return value != 0xFFFFFFFFu; }
};

struct RayHit {
  BodyId body;
  float fraction = 0.0f;
  glm::vec3 point{0.0f};
  glm::vec3 normal{0.0f};
};

/// Contacto nuevo entre dos cuerpos, tal como se entrega al llamante.
///
/// `normal` apunta del primer cuerpo hacia el segundo y `closing_speed` es la
/// velocidad relativa de acercamiento en ese punto (>= 0). Los puntos de
/// contacto se dan en coordenadas de mundo para cada cuerpo por separado:
/// con cuerpos penetrantes no coinciden. Las transformadas de ambos cuerpos se
/// incluyen porque durante el aviso el mundo está bloqueado: el observador no
/// puede consultarlas.
struct ContactEvent {
  BodyId first;
  BodyId second;
  glm::vec3 point_on_first{0.0f};
  glm::vec3 point_on_second{0.0f};
  glm::vec3 normal{0.0f};
  float closing_speed = 0.0f;
  glm::vec3 position_first{0.0f};
  glm::quat rotation_first{1.0f, 0.0f, 0.0f, 0.0f};
  glm::vec3 position_second{0.0f};
  glm::quat rotation_second{1.0f, 0.0f, 0.0f, 0.0f};
};

/// Se invoca durante `step`, dentro del bucle de contactos de Jolt. El
/// llamante no debe llamar a ningún método de `PhysicsWorld` desde aquí.
using ContactCallback = void (*)(void* context, const ContactEvent& event);

/// Número de aserciones de Jolt fallidas desde el arranque del proceso.
/// Pensado para tests: debe permanecer en 0 durante flujos correctos.
[[nodiscard]] std::uint64_t jolt_assert_count();

/// Mundo físico de paso fijo sobre Jolt.
///
/// - Un `step(dt)` equivale a un paso de simulación; el llamante controla la
///   cadencia mediante FixedStepClock.
/// - Determinista mientras se ejecute del mismo binario y en el mismo orden.
/// - No seguro para uso concurrente desde varios hilos.
class PhysicsWorld {
 public:
  PhysicsWorld();
  ~PhysicsWorld();

  PhysicsWorld(const PhysicsWorld&) = delete;
  PhysicsWorld& operator=(const PhysicsWorld&) = delete;

  BodyId add_static_box(const glm::vec3& half_extent,
                        const glm::vec3& position,
                        const glm::quat& rotation = kIdentity);
  BodyId add_dynamic_box(const glm::vec3& half_extent,
                         const glm::vec3& position, float mass,
                         const glm::quat& rotation = kIdentity);
  BodyId add_dynamic_sphere(float radius, const glm::vec3& position,
                            float mass, const glm::vec3& velocity,
                            bool continuous_collision);
  BodyId add_dynamic_capsule(float radius, float half_height_of_cylinder,
                             const glm::vec3& position, float mass);
  /// Cápsula dinámica con rotación bloqueada: no se vuelca y conserva el eje
  /// vertical. Pensada para el jugador controlado por velocidad.
  BodyId add_upright_capsule(float radius, float half_height_of_cylinder,
                             const glm::vec3& position, float mass);

  void set_transform(BodyId body, const glm::vec3& position,
                     const glm::quat& rotation = kIdentity);
  /// Saca o vuelve a meter un cuerpo en la simulación sin destruirlo. Un cuerpo
  /// inactivo conserva su transformada y velocidad, pero no se simula ni
  /// colisiona. Útil para ocultar al jugador mientras conduce.
  void set_body_active(BodyId body, bool active);
  /// Registra un observador de contactos nuevos. `callback` y `context` son
  /// punteros crudos: deben seguir vivos mientras el mundo exista. Pasar
  /// `nullptr` desactiva el aviso.
  void set_contact_callback(ContactCallback callback, void* context);
  void set_linear_velocity(BodyId body, const glm::vec3& velocity);
  void set_continuous_collision(BodyId body, bool enabled);
  /// Fuerza aplicada en el centro de masas; Jolt la limpia tras cada step.
  void add_force(BodyId body, const glm::vec3& force);
  /// Fuerza aplicada en un punto del mundo; genera par respecto al centro.
  void add_force_at(BodyId body, const glm::vec3& force,
                    const glm::vec3& point);

  [[nodiscard]] glm::vec3 position(BodyId body) const;
  [[nodiscard]] glm::quat rotation(BodyId body) const;
  [[nodiscard]] glm::vec3 linear_velocity(BodyId body) const;
  [[nodiscard]] float mass(BodyId body) const;
  [[nodiscard]] glm::vec3 accumulated_force(BodyId body) const;
  [[nodiscard]] glm::vec3 accumulated_torque(BodyId body) const;
  [[nodiscard]] glm::vec3 angular_velocity(BodyId body) const;

  void step(float dt);

  /// `ignore` permite excluir un cuerpo, por ejemplo el propio jugador.
  std::optional<RayHit> raycast(const glm::vec3& origin,
                                const glm::vec3& direction,
                                float max_distance,
                                BodyId ignore = BodyId{}) const;

  [[nodiscard]] std::size_t body_count() const;

 private:
  struct Impl;
  std::unique_ptr<Impl> impl_;
};

}  // namespace liberty::physics
