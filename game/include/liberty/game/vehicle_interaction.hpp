#pragma once

#include <glm/vec3.hpp>

#include "liberty/game/player_controller.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/physics/physics_world.hpp"

namespace liberty::game {

/// Entrada y salida del jugador de un vehículo [PROPUESTO].
///
/// - `enter` exige que el jugador esté a menos de `kEnterRadius` de la puerta y
///   saca su cápsula de la simulación; el jugador pasa a controlar el coche.
/// - `exit` recoloca la cápsula en la puerta, apoyada en el suelo con la misma
///   orientación y velocidad nula, y la devuelve a la simulación.
///
/// El llamante no debe actualizar al `PlayerController` mientras `driving()`
/// sea cierto: su cuerpo está fuera del mundo físico.
class VehicleInteraction {
 public:
  static constexpr float kEnterRadius = 2.0f;

  VehicleInteraction(physics::PhysicsWorld& world, VehicleController& vehicle,
                     PlayerController& player);

  [[nodiscard]] bool driving() const;
  /// Punto donde queda la cápsula al salir: lado izquierdo del chasis, sobre
  /// el suelo encontrado por raycast.
  [[nodiscard]] glm::vec3 door_position() const;
  [[nodiscard]] bool can_enter() const;

  bool enter();
  bool exit();

 private:
  physics::PhysicsWorld* world_;
  VehicleController* vehicle_;
  PlayerController* player_;
  bool driving_ = false;
};

}  // namespace liberty::game
