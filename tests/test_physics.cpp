#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <cmath>
#include <limits>
#include <optional>

#include <glm/geometric.hpp>
#include <glm/vec3.hpp>

#include "liberty/physics/physics_world.hpp"

namespace {

constexpr float kStep = 1.0f / 60.0f;

struct ContactProbe {
  int count = 0;
  float max_closing = 0.0f;
  bool bodies_valid = true;
  glm::vec3 normal{0.0f};
};

void record_contact(void* context,
                    const liberty::physics::ContactEvent& event) {
  auto* probe = static_cast<ContactProbe*>(context);
  ++probe->count;
  probe->max_closing = std::max(probe->max_closing, event.closing_speed);
  probe->bodies_valid =
      probe->bodies_valid && event.first.valid() && event.second.valid();
  probe->normal = event.normal;
}

}  // namespace

// Una caja dinamica debe caer, chocar con el suelo estatico y detenerse.
TEST_CASE("fisica: una caja cae y descansa sobre el suelo", "[physics]") {
  liberty::physics::PhysicsWorld world;

  world.add_static_box(glm::vec3(10.0f, 0.5f, 10.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
  const liberty::physics::BodyId box = world.add_dynamic_box(
      glm::vec3(0.5f, 0.5f, 0.5f), glm::vec3(0.0f, 3.0f, 0.0f), 10.0f);

  for (int i = 0; i < 180; ++i) {
    world.step(kStep);
  }

  const glm::vec3 pos = world.position(box);
  REQUIRE(std::abs(pos.y - 0.5f) < 0.1f);
  REQUIRE(glm::length(world.linear_velocity(box)) < 0.2f);
}

// Al aterrizar, el aviso de contactos debe informar una velocidad de cierre
// acercándose a la velocidad real de caída, con los dos cuerpos identificados.
TEST_CASE("fisica: el aviso de contactos informa el cierre", "[physics]") {
  liberty::physics::PhysicsWorld world;
  world.add_static_box(glm::vec3(10.0f, 0.5f, 10.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
  const liberty::physics::BodyId sphere = world.add_dynamic_sphere(
      0.5f, glm::vec3(0.0f, 3.0f, 0.0f), 10.0f, glm::vec3(0.0f), false);

  ContactProbe probe;
  world.set_contact_callback(&record_contact, &probe);

  for (int i = 0; i < 120; ++i) {
    world.step(kStep);
  }
  REQUIRE(world.position(sphere).y < 0.6f);

  REQUIRE(probe.count >= 1);
  // Caída de 2,5 m: unos 7 m/s; el primer contacto puede ser algo menor.
  REQUIRE(probe.max_closing > 4.0f);
  REQUIRE(probe.max_closing < 9.0f);
  REQUIRE(probe.bodies_valid);
  REQUIRE(std::abs(probe.normal.y) > 0.9f);
}

// Un cuerpo inactivo no cae ni colisiona; al reactivarlo vuelve a la simulación.
TEST_CASE("fisica: un cuerpo inactivo no se simula", "[physics]") {
  liberty::physics::PhysicsWorld world;
  world.add_static_box(glm::vec3(10.0f, 0.5f, 10.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
  const liberty::physics::BodyId box = world.add_dynamic_box(
      glm::vec3(0.5f, 0.5f, 0.5f), glm::vec3(0.0f, 3.0f, 0.0f), 10.0f);

  world.set_body_active(box, false);
  for (int i = 0; i < 60; ++i) {
    world.step(kStep);
  }
  REQUIRE(std::abs(world.position(box).y - 3.0f) < 1.0e-4f);

  world.set_body_active(box, true);
  for (int i = 0; i < 120; ++i) {
    world.step(kStep);
  }
  REQUIRE(world.position(box).y < 1.0f);
}

// El rayo sale del origen hacia +Z y debe cortar la cara frontal de la pared.
TEST_CASE("fisica: el raycast golpea la pared", "[physics]") {  liberty::physics::PhysicsWorld world;

  world.add_static_box(glm::vec3(2.0f, 2.0f, 0.025f),
                       glm::vec3(0.0f, 2.0f, 5.0f));

  const std::optional<liberty::physics::RayHit> hit = world.raycast(
      glm::vec3(0.0f, 2.0f, 0.0f), glm::vec3(0.0f, 0.0f, 1.0f), 10.0f);

  REQUIRE(hit.has_value());
  REQUIRE(std::abs(hit->fraction * 10.0f - 4.975f) < 0.1f);
  REQUIRE(std::abs(hit->point.z - 4.975f) < 0.1f);
  REQUIRE(hit->normal.z < -0.9f);
  REQUIRE(hit->body.valid());
}

// La esfera avanza 0.69 m por paso contra una pared de 0.05 m: sin CCD la
// atravesaria por tunneling, con CCD debe quedar antes del plano z = 10.
TEST_CASE("fisica: CCD evita atravesar una pared fina", "[physics]") {
  liberty::physics::PhysicsWorld world;

  world.add_static_box(glm::vec3(10.0f, 0.5f, 10.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
  world.add_static_box(glm::vec3(2.0f, 2.0f, 0.025f),
                       glm::vec3(0.0f, 2.0f, 10.0f));
  const liberty::physics::BodyId sphere = world.add_dynamic_sphere(
      0.2f, glm::vec3(0.0f, 1.0f, 0.0f), 5.0f,
      glm::vec3(0.0f, 0.0f, 41.6667f), true);

  for (int i = 0; i < 120; ++i) {
    world.step(kStep);
  }

  REQUIRE(world.position(sphere).z < 9.9f);
}

// La capsula con rotacion bloqueada debe caer de pie y conservar su eje.
TEST_CASE("fisica: la capsula vertical no se vuelca", "[physics]") {
  liberty::physics::PhysicsWorld world;

  world.add_static_box(glm::vec3(10.0f, 0.5f, 10.0f),
                       glm::vec3(0.0f, -0.5f, 0.0f));
  const liberty::physics::BodyId capsule = world.add_upright_capsule(
      0.35f, 0.55f, glm::vec3(0.0f, 3.0f, 0.0f), 80.0f);

  for (int i = 0; i < 180; ++i) {
    world.step(kStep);
  }

  const glm::vec3 pos = world.position(capsule);
  REQUIRE(std::abs(pos.y - 0.9f) < 0.1f);
  REQUIRE(world.rotation(capsule).w > 0.99f);
}

// El rayo debe poder descartar un cuerpo concreto y alcanzar el siguiente.
TEST_CASE("fisica: el raycast ignora el cuerpo indicado", "[physics]") {
  liberty::physics::PhysicsWorld world;

  const liberty::physics::BodyId near_wall =
      world.add_static_box(glm::vec3(2.0f, 2.0f, 0.025f),
                           glm::vec3(0.0f, 2.0f, 2.0f));
  world.add_static_box(glm::vec3(2.0f, 2.0f, 0.025f),
                       glm::vec3(0.0f, 2.0f, 5.0f));

  const std::optional<liberty::physics::RayHit> first = world.raycast(
      glm::vec3(0.0f, 2.0f, 0.0f), glm::vec3(0.0f, 0.0f, 1.0f), 10.0f);
  REQUIRE(first.has_value());
  REQUIRE(std::abs(first->fraction * 10.0f - 1.975f) < 0.1f);

  const std::optional<liberty::physics::RayHit> second = world.raycast(
      glm::vec3(0.0f, 2.0f, 0.0f), glm::vec3(0.0f, 0.0f, 1.0f), 10.0f,
      near_wall);
  REQUIRE(second.has_value());
  REQUIRE(std::abs(second->fraction * 10.0f - 4.975f) < 0.1f);
}

// Regresion de AddForce: la capa de vehiculo depende de que una fuerza conocida
// produzca exactamente F/m, sin amortiguamiento oculto del motor fisico.
TEST_CASE("fisica: fuerza conocida produce aceleracion conocida", "[physics]") {
  liberty::physics::PhysicsWorld world;
  const liberty::physics::BodyId box = world.add_dynamic_box(
      glm::vec3(0.5f, 0.5f, 0.5f), glm::vec3(0.0f, 100.0f, 0.0f), 1000.0f);
  for (int i = 0; i < 60; ++i) {
    world.add_force_at(box, glm::vec3(1000.0f, 0.0f, 0.0f),
                       glm::vec3(0.0f, 100.5f, 0.0f));
    world.step(kStep);
  }
  REQUIRE(std::abs(world.linear_velocity(box).x - 1.0f) < 0.05f);
}

// Regresion de AddForce en punto: fuerza x brazo debe generar el par esperado,
// que es como las ruedas transmiten guinada al chasis.
TEST_CASE("fisica: fuerza en punto genera par conocido", "[physics]") {
  liberty::physics::PhysicsWorld world;
  const liberty::physics::BodyId box = world.add_dynamic_box(
      glm::vec3(0.5f, 0.5f, 0.5f), glm::vec3(0.0f, 100.0f, 0.0f), 1000.0f);
  for (int i = 0; i < 60; ++i) {
    world.add_force_at(box, glm::vec3(0.0f, 0.0f, 1000.0f),
                       world.position(box) + glm::vec3(0.0f, 0.5f, 0.0f));
    world.step(kStep);
  }
  // tau = 0.5 m * 1000 N = 500 Nm; I = m/12*(1^2+1^2) = 166.7 kg m^2.
  REQUIRE(std::abs(world.angular_velocity(box).x - 3.0f) < 0.1f);
}

// Regresión: un cuerpo estático no tiene MotionProperties en Jolt.
TEST_CASE("fisica: consultas dinamicas sobre un cuerpo estatico devuelven cero",
          "[physics]") {
  liberty::physics::PhysicsWorld world;
  const auto ground = world.add_static_box(glm::vec3(10.0f, 0.5f, 10.0f),
                                           glm::vec3(0.0f, -0.5f, 0.0f));
  REQUIRE(ground.valid());
  REQUIRE(world.mass(ground) == 0.0f);
  REQUIRE(world.accumulated_force(ground) == glm::vec3(0.0f));
  REQUIRE(world.accumulated_torque(ground) == glm::vec3(0.0f));
}

// Regresión: al llenar el pool de cuerpos se devuelve un id inválido.
TEST_CASE("fisica: superar el limite de cuerpos devuelve un id invalido",
          "[physics]") {
  liberty::physics::PhysicsWorld world;
  std::size_t created = 0;
  liberty::physics::BodyId last{};
  for (int i = 0; i < 4097; ++i) {
    last = world.add_dynamic_sphere(
        0.1f, glm::vec3(static_cast<float>(i % 64), 1.0f,
                        static_cast<float>(i / 64)),
        1.0f, glm::vec3(0.0f), false);
    if (last.valid()) {
      ++created;
    }
  }
  REQUIRE(created == 4096);
  REQUIRE_FALSE(last.valid());
}

// Regresión: una masa no positiva o no finita hace que Jolt calcule una inercia
// inválida y contamine todo el mundo físico. El cuerpo se rechaza con un id
// inválido, igual que cuando se agota el pool.
TEST_CASE("fisica: masa invalida devuelve un id invalido", "[physics]") {
  liberty::physics::PhysicsWorld world;
  const glm::vec3 position(0.0f, 1.0f, 0.0f);

  REQUIRE_FALSE(
      world.add_dynamic_box(glm::vec3(0.5f), position, 0.0f).valid());
  REQUIRE_FALSE(
      world.add_dynamic_box(glm::vec3(0.5f), position, -3.0f).valid());
  REQUIRE_FALSE(world
                    .add_dynamic_box(glm::vec3(0.5f), position,
                                     std::numeric_limits<float>::quiet_NaN())
                    .valid());
  REQUIRE_FALSE(world
                    .add_dynamic_sphere(0.5f, position, 0.0f, glm::vec3(0.0f),
                                        false)
                    .valid());
}
