#pragma once

#include <cstdint>
#include <vector>

#include <glm/vec3.hpp>

#include "liberty/game/chase_camera.hpp"
#include "liberty/game/follow_camera.hpp"
#include "liberty/game/pedestrian.hpp"
#include "liberty/game/player_controller.hpp"
#include "liberty/game/vehicle_config.hpp"
#include "liberty/game/vehicle_controller.hpp"
#include "liberty/game/vehicle_interaction.hpp"
#include "liberty/physics/physics_world.hpp"

namespace liberty::game {

enum class BlockBoxKind : std::uint8_t { road, sidewalk, building, ground };

/// Caja estática de la manzana, expuesta para depuración y vistas.
struct BlockStaticBox {
  physics::BodyId body;
  glm::vec3 half_extent{0.0f};
  BlockBoxKind kind = BlockBoxKind::road;
};

/// Block 01: calle, coche, jugador, dos peatones y cámara en una sola escena
/// determinista [PROPUESTO].
///
/// La calle corre a lo largo de +Z: calzada de 8 m, aceras de 3,2 m y fachadas
/// a ambos lados. El coche aparca en el carril derecho mirando a +Z; el jugador
/// empieza junto a la puerta del conductor. Un peatón cruza la calle en
/// ping-pong y otro camina por la acera; el que cruza cede el paso al coche.
///
/// `update` ejecuta un paso completo: transición de vehículo, control del
/// jugador o del coche, peatones, física y cámaras. El llamante no debe llamar
/// a `PhysicsWorld::step` por su cuenta.
class Block01 {
 public:
  Block01();

  void update(const PlayerInput& on_foot, const VehicleInput& driving,
              bool toggle_vehicle, float dt);

  [[nodiscard]] bool driving() const;
  [[nodiscard]] const VehicleController& vehicle() const;
  [[nodiscard]] const PlayerController& player() const;
  [[nodiscard]] const VehicleInteraction& interaction() const;
  [[nodiscard]] const PedestrianController& crossing_pedestrian() const;
  [[nodiscard]] const PedestrianController& sidewalk_pedestrian() const;
  [[nodiscard]] const std::vector<BlockStaticBox>& static_boxes() const;
  /// Pose de la cámara activa: persecución si se conduce, seguimiento a pie.
  [[nodiscard]] CameraPose camera_pose() const;
  [[nodiscard]] physics::PhysicsWorld& world();
  [[nodiscard]] const physics::PhysicsWorld& world() const;

 private:
  void update_cameras(float dt);

  physics::PhysicsWorld world_;
  std::vector<BlockStaticBox> boxes_;
  VehicleController vehicle_;
  PlayerController player_;
  VehicleInteraction interaction_;
  PedestrianController crossing_;
  PedestrianController sidewalk_;
  ChaseCamera chase_;
  FollowCamera follow_;
  float foot_yaw_ = 3.14159265358979323846f;
};

}  // namespace liberty::game
