#include "liberty/physics/physics_world.hpp"

#include <Jolt/Jolt.h>

#include <Jolt/Core/Factory.h>
#include <Jolt/Core/JobSystemSingleThreaded.h>
#include <Jolt/Core/TempAllocator.h>
#include <Jolt/Physics/Body/BodyCreationSettings.h>
#include <Jolt/Physics/Body/BodyFilter.h>
#include <Jolt/Physics/Body/BodyInterface.h>
#include <Jolt/Physics/Body/BodyLock.h>
#include <Jolt/Physics/Collision/BroadPhase/BroadPhaseLayer.h>
#include <Jolt/Physics/Collision/CastResult.h>
#include <Jolt/Physics/Collision/ContactListener.h>
#include <Jolt/Physics/Collision/ObjectLayer.h>
#include <Jolt/Physics/Collision/RayCast.h>
#include <Jolt/Physics/Collision/Shape/BoxShape.h>
#include <Jolt/Physics/Collision/Shape/CapsuleShape.h>
#include <Jolt/Physics/Collision/Shape/SphereShape.h>
#include <Jolt/Physics/PhysicsSystem.h>
#include <Jolt/RegisterTypes.h>

#include <atomic>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <mutex>
#include <vector>

namespace {

std::atomic<std::uint64_t> g_jolt_assert_count{0};

}  // namespace

namespace liberty::physics {

std::uint64_t jolt_assert_count() {
  return g_jolt_assert_count.load(std::memory_order_relaxed);
}

}  // namespace liberty::physics

namespace {

namespace Layers {
constexpr JPH::ObjectLayer kNonMoving = 0;
constexpr JPH::ObjectLayer kMoving = 1;
constexpr unsigned int kCount = 2;
}  // namespace Layers

constexpr JPH::BroadPhaseLayer kBroadPhaseNonMoving(0);
constexpr JPH::BroadPhaseLayer kBroadPhaseMoving(1);

class BroadPhaseLayers final : public JPH::BroadPhaseLayerInterface {
 public:
  BroadPhaseLayers() {
    object_to_broad_phase_[Layers::kNonMoving] = kBroadPhaseNonMoving;
    object_to_broad_phase_[Layers::kMoving] = kBroadPhaseMoving;
  }

  unsigned int GetNumBroadPhaseLayers() const override { return Layers::kCount; }

  JPH::BroadPhaseLayer GetBroadPhaseLayer(
      JPH::ObjectLayer layer) const override {
    return object_to_broad_phase_[layer];
  }

#if defined(JPH_EXTERNAL_PROFILE) || defined(JPH_PROFILE_ENABLED)
  const char* GetBroadPhaseLayerName(
      JPH::BroadPhaseLayer layer) const override {
    return layer.GetValue() == kBroadPhaseNonMoving.GetValue() ? "NON_MOVING"
                                                               : "MOVING";
  }
#endif

 private:
  JPH::BroadPhaseLayer object_to_broad_phase_[Layers::kCount];
};

class ObjectVsBroadPhaseFilter final
    : public JPH::ObjectVsBroadPhaseLayerFilter {
 public:
  bool ShouldCollide(JPH::ObjectLayer layer,
                     JPH::BroadPhaseLayer broad_phase) const override {
    if (layer == Layers::kNonMoving) {
      return broad_phase.GetValue() == kBroadPhaseMoving.GetValue();
    }
    return true;
  }
};

class ObjectPairFilter final : public JPH::ObjectLayerPairFilter {
 public:
  bool ShouldCollide(JPH::ObjectLayer first,
                     JPH::ObjectLayer second) const override {
    return !(first == Layers::kNonMoving && second == Layers::kNonMoving);
  }
};

class IgnoreBodyFilter final : public JPH::IgnoreSingleBodyFilter {
 public:
  explicit IgnoreBodyFilter(JPH::BodyID ignored)
      : JPH::IgnoreSingleBodyFilter(ignored) {}
};

void initialize_jolt() {
  static std::once_flag once;
  std::call_once(once, [] {
    // Las aserciones de Jolt se registran en stderr en lugar de romper el
    // proceso: un fallo debe verse como test rojo, no como breakpoint mudo.
#if defined(JPH_ENABLE_ASSERTS)
    JPH::AssertFailed = [](const char* expression, const char* message,
                           const char* file,
                           unsigned int line) -> bool {
      g_jolt_assert_count.fetch_add(1, std::memory_order_relaxed);
      std::fprintf(stderr, "Jolt assert: %s%s%s at %s:%u\n", expression,
                   message != nullptr ? " - " : "",
                   message != nullptr ? message : "", file, line);
      // false: nunca disparar el breakpoint del depurador (SIGTRAP en Debug).
      return false;
    };
#endif
    JPH::RegisterDefaultAllocator();
    JPH::Factory::sInstance = new JPH::Factory();
    JPH::RegisterTypes();
    std::atexit([] {
      if (JPH::Factory::sInstance != nullptr) {
        JPH::UnregisterTypes();
        delete JPH::Factory::sInstance;
        JPH::Factory::sInstance = nullptr;
      }
    });
  });
}

JPH::Vec3 to_jolt(const glm::vec3& value) {
  return JPH::Vec3(value.x, value.y, value.z);
}

JPH::RVec3 to_jolt_position(const glm::vec3& value) {
  return JPH::RVec3(value.x, value.y, value.z);
}

JPH::Quat to_jolt(const glm::quat& value) {
  return JPH::Quat(value.x, value.y, value.z, value.w);
}

// Jolt se compila en precisión simple: RVec3 es un alias de Vec3, así que una
// sola sobrecarga cubre ambos tipos.
glm::vec3 from_jolt(const JPH::Vec3& value) {
  return glm::vec3(value.GetX(), value.GetY(), value.GetZ());
}

glm::quat from_jolt(const JPH::Quat& value) {
  return glm::quat(value.GetW(), value.GetX(), value.GetY(), value.GetZ());
}

/// Traduce los contactos nuevos de Jolt al contrato propio. Solo lee estado
/// del cuerpo: no llama a la interfaz del mundo, que está bloqueada durante
/// `PhysicsSystem::Update`.
class ContactReporter final : public JPH::ContactListener {
 public:
  liberty::physics::ContactCallback callback = nullptr;
  void* context = nullptr;

  void OnContactAdded(const JPH::Body& first, const JPH::Body& second,
                      const JPH::ContactManifold& manifold,
                      JPH::ContactSettings& /*settings*/) override {
    if (callback == nullptr) {
      return;
    }

    const JPH::RVec3 point_first = manifold.GetWorldSpaceContactPointOn1(0);
    const JPH::RVec3 point_second = manifold.GetWorldSpaceContactPointOn2(0);
    const JPH::Vec3 relative = velocity_at(first, point_first) -
                               velocity_at(second, point_second);
    // La normal del manifold apunta del cuerpo 1 al 2; si se acercan, la
    // velocidad relativa de 1 respecto de 2 tiene componente positiva.
    const float closing = relative.Dot(manifold.mWorldSpaceNormal);
    if (closing <= 0.05f) {
      return;
    }

    liberty::physics::ContactEvent event;
    event.first =
        liberty::physics::BodyId{first.GetID().GetIndexAndSequenceNumber()};
    event.second =
        liberty::physics::BodyId{second.GetID().GetIndexAndSequenceNumber()};
    event.point_on_first = from_jolt(point_first);
    event.point_on_second = from_jolt(point_second);
    event.normal = from_jolt(manifold.mWorldSpaceNormal);
    event.closing_speed = closing;
    event.position_first = from_jolt(first.GetPosition());
    event.rotation_first = from_jolt(first.GetRotation());
    event.position_second = from_jolt(second.GetPosition());
    event.rotation_second = from_jolt(second.GetRotation());
    callback(context, event);
  }

 private:
  static JPH::Vec3 velocity_at(const JPH::Body& body,
                               const JPH::RVec3& point) {
    const JPH::Vec3 arm(point - body.GetCenterOfMassPosition());
    return body.GetLinearVelocity() +
           body.GetAngularVelocity().Cross(arm);
  }
};

}  // namespace

namespace liberty::physics {

struct PhysicsWorld::Impl {
  JPH::TempAllocatorImpl temp_allocator{16 * 1024 * 1024};
  JPH::JobSystemSingleThreaded job_system{2048};
  BroadPhaseLayers broad_phase_layers;
  ObjectVsBroadPhaseFilter object_vs_broad_phase;
  ObjectPairFilter object_pairs;
  ContactReporter contact_reporter;
  JPH::PhysicsSystem system;
  std::vector<JPH::BodyID> bodies;
  std::vector<bool> active;  // Paralelo a `bodies`: presente en la simulación.

  Impl() {
    system.Init(4096, 0, 8192, 2048, broad_phase_layers,
                object_vs_broad_phase, object_pairs);
    system.SetGravity(JPH::Vec3(0.0f, -9.81f, 0.0f));
    system.SetContactListener(&contact_reporter);
  }

  ~Impl() {
    JPH::BodyInterface& interface = system.GetBodyInterface();
    for (std::size_t i = 0; i < bodies.size(); ++i) {
      const JPH::BodyID& id = bodies[i];
      if (!id.IsInvalid()) {
        if (active[i]) {
          interface.RemoveBody(id);
        }
        interface.DestroyBody(id);
      }
    }
  }

  JPH::BodyID create(const JPH::Shape* shape, const glm::vec3& position,
                     const glm::quat& rotation, JPH::EMotionType motion,
                     float mass, bool continuous_collision,
                     JPH::EAllowedDOFs allowed_dofs = JPH::EAllowedDOFs::All) {
    // Una masa no positiva o no finita hace que Jolt calcule una inercia
    // inválida (NaN) y propaga el error a todo el mundo físico: se rechaza el
    // cuerpo devolviendo un id inválido, igual que cuando se agota el pool.
    if (motion == JPH::EMotionType::Dynamic &&
        !(std::isfinite(mass) && mass > 0.0f)) {
      return JPH::BodyID();
    }
    const JPH::ObjectLayer layer =
        motion == JPH::EMotionType::Static ? Layers::kNonMoving
                                           : Layers::kMoving;
    JPH::BodyCreationSettings settings(shape, to_jolt_position(position),
                                       to_jolt(rotation), motion, layer);
    settings.mFriction = 0.8f;
    settings.mRestitution = 0.0f;
    settings.mAllowedDOFs = allowed_dofs;
    // Jolt activa 0,05 de amortiguamiento lineal/angular por defecto. En un
    // vehículo eso equivale a miles de newtons de resistencia a alta velocidad
    // y falsea las mediciones de aceleración; las pérdidas reales se modelan
    // explícitamente (rodadura, frenos, aerodinámica futura).
    settings.mLinearDamping = 0.0f;
    settings.mAngularDamping = 0.0f;
    if (motion == JPH::EMotionType::Dynamic) {
      settings.mOverrideMassProperties =
          JPH::EOverrideMassProperties::CalculateInertia;
      settings.mMassPropertiesOverride.mMass = mass;
      settings.mMotionQuality = continuous_collision
                                    ? JPH::EMotionQuality::LinearCast
                                    : JPH::EMotionQuality::Discrete;
    }
    JPH::BodyInterface& interface = system.GetBodyInterface();
    JPH::Body* body = interface.CreateBody(settings);
    if (body == nullptr) {
      // Se agotó el límite de cuerpos de PhysicsSystem::Init: se devuelve un
      // id inválido en lugar de desreferenciar nullptr.
      return JPH::BodyID();
    }
    interface.AddBody(body->GetID(), JPH::EActivation::Activate);
    bodies.push_back(body->GetID());
    active.push_back(true);
    return body->GetID();
  }
};

PhysicsWorld::PhysicsWorld() {
  // Jolt exige el allocator y la factory registrados antes de crear objetos.
  initialize_jolt();
  impl_ = std::make_unique<Impl>();
}

PhysicsWorld::~PhysicsWorld() = default;

BodyId PhysicsWorld::add_static_box(const glm::vec3& half_extent,
                                    const glm::vec3& position,
                                    const glm::quat& rotation) {
  const JPH::BodyID id =
      impl_->create(new JPH::BoxShape(to_jolt(half_extent)), position, rotation,
                    JPH::EMotionType::Static, 0.0f, false);
  return BodyId{id.GetIndexAndSequenceNumber()};
}

BodyId PhysicsWorld::add_dynamic_box(const glm::vec3& half_extent,
                                     const glm::vec3& position, float mass,
                                     const glm::quat& rotation) {
  const JPH::BodyID id =
      impl_->create(new JPH::BoxShape(to_jolt(half_extent)), position, rotation,
                    JPH::EMotionType::Dynamic, mass, false);
  return BodyId{id.GetIndexAndSequenceNumber()};
}

BodyId PhysicsWorld::add_dynamic_sphere(float radius,
                                        const glm::vec3& position, float mass,
                                        const glm::vec3& velocity,
                                        bool continuous_collision) {
  const JPH::BodyID id =
      impl_->create(new JPH::SphereShape(radius), position, kIdentity,
                    JPH::EMotionType::Dynamic, mass, continuous_collision);
  if (!id.IsInvalid()) {
    impl_->system.GetBodyInterface().SetLinearVelocity(id, to_jolt(velocity));
  }
  return BodyId{id.GetIndexAndSequenceNumber()};
}

BodyId PhysicsWorld::add_dynamic_capsule(float radius,
                                         float half_height_of_cylinder,
                                         const glm::vec3& position,
                                         float mass) {
  const JPH::BodyID id =
      impl_->create(new JPH::CapsuleShape(half_height_of_cylinder, radius),
                    position, kIdentity, JPH::EMotionType::Dynamic, mass,
                    false);
  return BodyId{id.GetIndexAndSequenceNumber()};
}

BodyId PhysicsWorld::add_upright_capsule(float radius,
                                         float half_height_of_cylinder,
                                         const glm::vec3& position,
                                         float mass) {
  const JPH::EAllowedDOFs translation =
      JPH::EAllowedDOFs::TranslationX | JPH::EAllowedDOFs::TranslationY |
      JPH::EAllowedDOFs::TranslationZ;
  const JPH::BodyID id =
      impl_->create(new JPH::CapsuleShape(half_height_of_cylinder, radius),
                    position, kIdentity, JPH::EMotionType::Dynamic, mass,
                    false, translation);
  return BodyId{id.GetIndexAndSequenceNumber()};
}

void PhysicsWorld::set_transform(BodyId body, const glm::vec3& position,
                                 const glm::quat& rotation) {
  if (!body.valid()) {
    return;
  }
  impl_->system.GetBodyInterface().SetPositionAndRotation(
      JPH::BodyID(body.value), to_jolt_position(position), to_jolt(rotation),
      JPH::EActivation::Activate);
}

void PhysicsWorld::set_body_active(BodyId body, bool active) {
  if (!body.valid()) {
    return;
  }
  for (std::size_t i = 0; i < impl_->bodies.size(); ++i) {
    if (impl_->bodies[i].GetIndexAndSequenceNumber() != body.value) {
      continue;
    }
    if (impl_->active[i] == active) {
      return;
    }
    JPH::BodyInterface& interface = impl_->system.GetBodyInterface();
    if (active) {
      interface.AddBody(impl_->bodies[i], JPH::EActivation::Activate);
    } else {
      interface.RemoveBody(impl_->bodies[i]);
    }
    impl_->active[i] = active;
    return;
  }
}

void PhysicsWorld::set_contact_callback(ContactCallback callback,
                                        void* context) {
  impl_->contact_reporter.callback = callback;
  impl_->contact_reporter.context = context;
}

void PhysicsWorld::set_linear_velocity(BodyId body,
                                       const glm::vec3& velocity) {
  if (!body.valid()) {
    return;
  }
  impl_->system.GetBodyInterface().SetLinearVelocity(
      JPH::BodyID(body.value), to_jolt(velocity));
}

void PhysicsWorld::set_continuous_collision(BodyId body, bool enabled) {
  if (!body.valid()) {
    return;
  }
  impl_->system.GetBodyInterface().SetMotionQuality(
      JPH::BodyID(body.value), enabled ? JPH::EMotionQuality::LinearCast
                                       : JPH::EMotionQuality::Discrete);
}

void PhysicsWorld::add_force(BodyId body, const glm::vec3& force) {
  if (!body.valid()) {
    return;
  }
  impl_->system.GetBodyInterface().AddForce(JPH::BodyID(body.value),
                                            to_jolt(force));
}

void PhysicsWorld::add_force_at(BodyId body, const glm::vec3& force,
                                const glm::vec3& point) {
  if (!body.valid()) {
    return;
  }
  impl_->system.GetBodyInterface().AddForce(
      JPH::BodyID(body.value), to_jolt(force), to_jolt_position(point));
}

glm::vec3 PhysicsWorld::position(BodyId body) const {
  if (!body.valid()) {
    return glm::vec3(0.0f);
  }
  return from_jolt(
      impl_->system.GetBodyInterface().GetPosition(JPH::BodyID(body.value)));
}

glm::quat PhysicsWorld::rotation(BodyId body) const {
  if (!body.valid()) {
    return kIdentity;
  }
  return from_jolt(
      impl_->system.GetBodyInterface().GetRotation(JPH::BodyID(body.value)));
}

glm::vec3 PhysicsWorld::linear_velocity(BodyId body) const {
  if (!body.valid()) {
    return glm::vec3(0.0f);
  }
  return from_jolt(impl_->system.GetBodyInterface().GetLinearVelocity(
      JPH::BodyID(body.value)));
}

float PhysicsWorld::mass(BodyId body) const {
  if (!body.valid()) {
    return 0.0f;
  }
  const JPH::BodyID id(body.value);
  JPH::BodyLockRead lock(impl_->system.GetBodyLockInterface(), id);
  if (!lock.Succeeded()) {
    return 0.0f;
  }
  // Los cuerpos estáticos no tienen MotionProperties en Jolt.
  if (lock.GetBody().IsStatic()) {
    return 0.0f;
  }
  const float inverse = lock.GetBody().GetMotionProperties()->GetInverseMass();
  return inverse > 0.0f ? 1.0f / inverse : 0.0f;
}

glm::vec3 PhysicsWorld::accumulated_force(BodyId body) const {
  if (!body.valid()) {
    return glm::vec3(0.0f);
  }
  const JPH::BodyID id(body.value);
  JPH::BodyLockRead lock(impl_->system.GetBodyLockInterface(), id);
  if (!lock.Succeeded()) {
    return glm::vec3(0.0f);
  }
  if (lock.GetBody().IsStatic()) {
    return glm::vec3(0.0f);
  }
  return from_jolt(lock.GetBody().GetAccumulatedForce());
}

glm::vec3 PhysicsWorld::accumulated_torque(BodyId body) const {
  if (!body.valid()) {
    return glm::vec3(0.0f);
  }
  const JPH::BodyID id(body.value);
  JPH::BodyLockRead lock(impl_->system.GetBodyLockInterface(), id);
  if (!lock.Succeeded()) {
    return glm::vec3(0.0f);
  }
  if (lock.GetBody().IsStatic()) {
    return glm::vec3(0.0f);
  }
  return from_jolt(lock.GetBody().GetAccumulatedTorque());
}

glm::vec3 PhysicsWorld::angular_velocity(BodyId body) const {
  if (!body.valid()) {
    return glm::vec3(0.0f);
  }
  return from_jolt(impl_->system.GetBodyInterface().GetAngularVelocity(
      JPH::BodyID(body.value)));
}

void PhysicsWorld::step(float dt) {
  if (dt <= 0.0f) {
    return;
  }
  impl_->system.Update(dt, 1, &impl_->temp_allocator, &impl_->job_system);
}

std::optional<RayHit> PhysicsWorld::raycast(const glm::vec3& origin,
                                            const glm::vec3& direction,
                                            float max_distance,
                                            BodyId ignore) const {
  if (max_distance <= 0.0f) {
    return std::nullopt;
  }
  const JPH::RRayCast ray(
      to_jolt_position(origin),
      to_jolt(direction * max_distance));
  JPH::RayCastResult result;
  const IgnoreBodyFilter body_filter(JPH::BodyID(ignore.value));
  if (!impl_->system.GetNarrowPhaseQuery().CastRay(
          ray, result, JPH::BroadPhaseLayerFilter{}, JPH::ObjectLayerFilter{},
          body_filter)) {
    return std::nullopt;
  }
  const JPH::RVec3 point = ray.GetPointOnRay(result.mFraction);
  RayHit hit;
  hit.body = BodyId{result.mBodyID.GetIndexAndSequenceNumber()};
  hit.fraction = result.mFraction;
  hit.point = from_jolt(point);
  JPH::BodyLockRead lock(impl_->system.GetBodyLockInterface(), result.mBodyID);
  if (lock.Succeeded()) {
    hit.normal = from_jolt(lock.GetBody().GetWorldSpaceSurfaceNormal(
        result.mSubShapeID2, point));
  }
  return hit;
}

std::size_t PhysicsWorld::body_count() const {
  return impl_->bodies.size();
}

}  // namespace liberty::physics
