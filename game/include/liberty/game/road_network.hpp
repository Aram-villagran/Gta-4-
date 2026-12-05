#pragma once

#include <cstddef>
#include <cstdint>
#include <vector>

#include <glm/vec2.hpp>

namespace liberty::game {

/// Identificador de nodo viario (intersección o extremo de calle).
using RoadNodeId = std::uint32_t;
/// Identificador de carril.
using LaneId = std::uint32_t;

/// Nodo de la red: una intersección o el extremo de una calle.
struct RoadNode {
  glm::vec2 position{0.0f};  // metros, plano XZ
};

/// Carril recto entre dos nodos, desplazado lateralmente respecto al eje A→B.
///
/// La geometría es fija: `start` y `end` son los puntos del eje del carril en
/// los nodos y la longitud es su distancia. El desplazamiento es positivo a la
/// **izquierda** del sentido de marcha A→B; con conducción por la derecha, un
/// carril de ida usa desplazamiento negativo.
struct Lane {
  RoadNodeId from = 0;
  RoadNodeId to = 0;
  glm::vec2 start{0.0f};
  glm::vec2 end{0.0f};
  float length = 0.0f;         // m
  float speed_limit = 0.0f;    // m/s
  float lateral_offset = 0.0f;  // m, positivo a la izquierda de A→B
  std::vector<LaneId> next;    // carriles alcanzables al final del carril
};

/// Red viaria mínima para navegación y tráfico [PROPUESTO].
///
/// Modelo de P3.1: nodos y carriles rectos de nodo a nodo. Una intersección es
/// un único nodo, de modo que los carriles se cruzan en un punto y los giros
/// cambian de rumbo de golpe; las curvas, los carriles de giro y la prioridad
/// en la intersección llegan en P3.3–P3.4. Las conexiones solo se aceptan
/// entre carriles contiguos (el final de uno es el origen del otro).
///
/// La red es inmutable una vez construida salvo por `connect`; no asigna en
/// las consultas y no usa estado global, así que dos redes iguales son
/// idénticas bit a bit.
class RoadNetwork {
 public:
  static constexpr float kDefaultSpeedLimit = 13.9f;  // m/s (~50 km/h)
  static constexpr float kDefaultLaneOffset = 1.75f;  // m, medio carril

  RoadNodeId add_node(const glm::vec2& position);

  /// Añade un carril recto de `from` a `to` desplazado `offset` metros a la
  /// izquierda del eje A→B (negativo = derecha).
  LaneId add_lane(RoadNodeId from, RoadNodeId to, float offset = 0.0f,
                  float speed_limit = kDefaultSpeedLimit);

  /// Conecta dos carriles contiguos: exige que `from` termine en el nodo donde
  /// empieza `to`. Devuelve falso y no cambia nada si no son contiguos.
  bool connect(LaneId from, LaneId to);

  [[nodiscard]] std::size_t node_count() const;
  [[nodiscard]] std::size_t lane_count() const;
  [[nodiscard]] const RoadNode& node(RoadNodeId id) const;
  [[nodiscard]] const Lane& lane(LaneId id) const;

  /// Punto del eje del carril a `s` metros del inicio, acotado a su longitud.
  [[nodiscard]] glm::vec2 point_at(LaneId id, float s) const;
  /// Punto del eje desplazado `lateral` metros a la izquierda del sentido de
  /// marcha (negativo = derecha), a `s` metros del inicio.
  [[nodiscard]] glm::vec2 point_at_offset(LaneId id, float s,
                                          float lateral) const;
  /// Rumbo del carril en radianes (giro alrededor de +Y; 0 = +Z). Constante en
  /// un carril recto.
  [[nodiscard]] float heading_at(LaneId id) const;
  [[nodiscard]] const std::vector<LaneId>& next_lanes(LaneId id) const;

  /// Manzana de prueba en cruz: un nodo central, cuatro extremos a
  /// `arm_length` metros y dos carriles por brazo (ida y vuelta, por la
  /// derecha). Los carriles de entrada se conectan solo con la continuación
  /// recta; los giros se añaden en P3.4.
  static RoadNetwork make_cross(float arm_length = 40.0f,
                                float lane_offset = kDefaultLaneOffset,
                                float speed_limit = kDefaultSpeedLimit);

  /// Circuito de prueba: cuadrado de `side_length` metros recorrido en un solo
  /// sentido y por la derecha, con cuatro carriles rectos enlazados en anillo.
  /// Los giros de 90° en los nodos se resuelven con la anticipación de giro del
  /// seguidor; no hay prioridad ni semáforos hasta P3.4.
  static RoadNetwork make_ring(float side_length = 100.0f,
                               float lane_offset = kDefaultLaneOffset,
                               float speed_limit = kDefaultSpeedLimit);

 private:
  std::vector<RoadNode> nodes_;
  std::vector<Lane> lanes_;
};

}  // namespace liberty::game
