#pragma once

#include <cmath>
#include <cstdint>

namespace liberty::core {

/// Configuración del paso fijo de simulación.
struct FrameConfig {
  /// Duración de un paso de simulación en segundos (60 Hz por defecto).
  double fixed_dt = 1.0 / 60.0;
  /// Máximo de pasos ejecutables en una sola llamada a advance().
  int max_steps_per_advance = 4;
  /// Tope de tiempo de pared aceptado por llamada; el exceso se descarta.
  double max_elapsed_clamp = 0.25;
};

/// Reloj de paso fijo con acumulador.
///
/// El reloj no simula nada: solo decide cuántos pasos fijos deben ejecutarse
/// para un tiempo de pared dado, y expone el factor de interpolación `alpha`
/// para el render. La simulación nunca lee el reloj de pared (ADR-0006).
class FixedStepClock {
 public:
  explicit FixedStepClock(const FrameConfig& config = FrameConfig{})
      : config_(config) {}

  /// Alimenta tiempo de pared transcurrido y devuelve el número de pasos a
  /// ejecutar. Debe llamarse una vez por frame.
  int advance(double elapsed_seconds) {
    // Un paso no positivo no divide el tiempo en tramos: sin esta guarda el
    // bucle de abajo nunca avanzaría pero `alpha()` y el descarte dividirían
    // por cero y envenenarían el acumulador con NaN/infinito.
    if (!(elapsed_seconds > 0.0) || !(config_.fixed_dt > 0.0)) {
      return 0;
    }
    if (elapsed_seconds > config_.max_elapsed_clamp) {
      dropped_seconds_ += elapsed_seconds - config_.max_elapsed_clamp;
      elapsed_seconds = config_.max_elapsed_clamp;
    }
    accumulator_ += elapsed_seconds;

    int steps = 0;
    while (accumulator_ >= config_.fixed_dt &&
           steps < config_.max_steps_per_advance) {
      accumulator_ -= config_.fixed_dt;
      ++steps;
    }

    // Si se alcanzó el tope de pasos, se descartan los pasos completos
    // restantes en lugar de acumular deuda (evita el "spiral of death").
    if (accumulator_ >= config_.fixed_dt) {
      const double whole =
          std::floor(accumulator_ / config_.fixed_dt) * config_.fixed_dt;
      dropped_seconds_ += whole;
      accumulator_ -= whole;
    }

    step_count_ += static_cast<std::uint64_t>(steps);
    return steps;
  }

  /// Factor de interpolación en [0, 1) entre el estado anterior y el actual.
  double alpha() const {
    return config_.fixed_dt > 0.0 ? accumulator_ / config_.fixed_dt : 0.0;
  }

  double accumulator() const { return accumulator_; }
  double dropped_seconds() const { return dropped_seconds_; }
  std::uint64_t step_count() const { return step_count_; }
  const FrameConfig& config() const { return config_; }

 private:
  FrameConfig config_;
  double accumulator_ = 0.0;
  double dropped_seconds_ = 0.0;
  std::uint64_t step_count_ = 0;
};

}  // namespace liberty::core
