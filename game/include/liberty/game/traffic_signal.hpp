#pragma once

#include <cstddef>
#include <vector>

#include "liberty/game/road_network.hpp"

namespace liberty::game {

/// Color de la señal para un carril de aproximación.
enum class SignalState { Red, Amber, Green };

/// Tiempos del ciclo semafórico [PROPUESTO].
struct TrafficSignalConfig {
  float green = 8.0f;            // s de verde por fase
  float amber = 2.0f;            // s de ámbar
  float all_red = 1.0f;          // s de rojo general entre fases
  float priority_hold = 8.0f;    // s de verde forzado por preempción
  float priority_max = 24.0f;    // s máximos de preempción acumulada
};

/// Semáforo de una intersección con fases fijas y preempción [PROPUESTO].
///
/// Cada fase es el conjunto de carriles de aproximación que comparten verde.
/// El ciclo es: verde de la fase, ámbar, rojo general, verde de la siguiente.
/// Un carril que no aparece en ninguna fase no está controlado y se considera
/// siempre en verde.
///
/// La preempción (`request_priority`) lleva el ciclo al inicio del verde de la
/// fase del carril solicitado y lo mantiene ahí hasta `priority_hold` segundos,
/// sin acumular más de `priority_max`. Es el mecanismo del vehículo de
/// emergencia: no inventa un semáforo nuevo, solo adelanta y prolonga el verde
/// que ese carril ya tenía reservado.
///
/// No asigna en las consultas ni usa estado global.
class TrafficSignal {
 public:
  explicit TrafficSignal(
      std::vector<std::vector<LaneId>> phases,
      const TrafficSignalConfig& config = TrafficSignalConfig{});

  /// Avanza el reloj del ciclo un paso fijo.
  void update(float dt);

  /// Color que ve un carril de aproximación.
  [[nodiscard]] SignalState state(LaneId lane) const;
  /// Verdadero si `lane` pertenece a alguna fase del semáforo.
  [[nodiscard]] bool controls(LaneId lane) const;
  /// Fase activa (índice).
  [[nodiscard]] int phase() const;
  /// Segundos hasta el inicio del próximo verde del carril; 0 si ya está verde.
  [[nodiscard]] float time_to_green(LaneId lane) const;
  [[nodiscard]] std::size_t phase_count() const;
  [[nodiscard]] const TrafficSignalConfig& config() const;

  /// Pide el verde para la fase del carril `lane` (preempción).
  void request_priority(LaneId lane);
  [[nodiscard]] bool priority_active() const;
  /// Segundos de preempción restantes.
  [[nodiscard]] float priority_remaining() const;

 private:
  [[nodiscard]] int phase_of(LaneId lane) const;
  [[nodiscard]] float segment() const;

  std::vector<std::vector<LaneId>> phases_;
  TrafficSignalConfig config_;
  int phase_ = 0;
  float phase_elapsed_ = 0.0f;
  int priority_phase_ = 0;
  float priority_remaining_ = 0.0f;
  bool priority_active_ = false;
  // Preempción pedida mientras otra fase seguía en verde: no se salta
  // directo, se corta ese verde a ámbar y se espera al todo-rojo que ya
  // trae el resto del segmento antes de aterrizar en `priority_target_`.
  bool priority_pending_ = false;
  int priority_target_ = 0;
};

}  // namespace liberty::game
