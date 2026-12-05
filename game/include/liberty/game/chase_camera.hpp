#pragma once

#include "liberty/game/follow_camera.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/physics/physics_world.hpp"

namespace liberty::game {

/// Cámara de conducción en tercera persona [PROPUESTO].
///
/// Se sitúa detrás del vehículo, por encima del centro del chasis, con un
/// retardo angular acotado en la guiñada (no gira solidaria al coche) y usa
/// `FollowCamera` para la distancia y la colisión: nunca atraviesa geometría.
class ChaseCamera {
 public:
  ChaseCamera(physics::PhysicsWorld& world, const VehicleController& vehicle,
              float distance = 6.5f, float height = 1.10f,
              float pitch = 0.22f);

  /// Avanza la persecución. Con `dt <= 0` solo fija la orientación inicial.
  void update(float dt);

  [[nodiscard]] CameraPose pose() const;
  [[nodiscard]] float distance() const;
  [[nodiscard]] float yaw() const;

 private:
  const VehicleController* vehicle_;
  FollowCamera follow_;
  float height_;
  float pitch_;
  float yaw_ = 0.0f;
  bool initialized_ = false;
};

}  // namespace liberty::game
