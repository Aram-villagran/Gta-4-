#include "liberty/game/traffic_signal.hpp"

#include <algorithm>
#include <utility>

namespace liberty::game {

TrafficSignal::TrafficSignal(std::vector<std::vector<LaneId>> phases,
                             const TrafficSignalConfig& config)
    : phases_(std::move(phases)), config_(config) {}

float TrafficSignal::segment() const {
  return config_.green + config_.amber + config_.all_red;
}

int TrafficSignal::phase_of(LaneId lane) const {
  for (std::size_t i = 0; i < phases_.size(); ++i) {
    for (const LaneId id : phases_[i]) {
      if (id == lane) {
        return static_cast<int>(i);
      }
    }
  }
  return -1;
}

bool TrafficSignal::controls(LaneId lane) const { return phase_of(lane) >= 0; }

std::size_t TrafficSignal::phase_count() const { return phases_.size(); }

const TrafficSignalConfig& TrafficSignal::config() const { return config_; }

int TrafficSignal::phase() const { return phase_; }

void TrafficSignal::update(float dt) {
  phase_elapsed_ += dt;

  if (priority_active_) {
    // Verde forzado: el ciclo no avanza y se queda al inicio del verde de la
    // fase prioritaria.
    priority_remaining_ -= dt;
    phase_ = priority_phase_;
    phase_elapsed_ = 0.0f;
    if (priority_remaining_ <= 0.0f) {
      priority_active_ = false;
      priority_remaining_ = 0.0f;
    }
    return;
  }

  const float total = segment();
  while (total > 0.0f && phase_elapsed_ >= total) {
    phase_elapsed_ -= total;
    if (priority_pending_) {
      // El resto del segmento ya hizo de todo-rojo (ninguna fase marca
      // verde durante [green+amber, total)): aterriza en la prioritaria.
      phase_ = priority_target_;
      priority_pending_ = false;
      priority_active_ = true;
      priority_phase_ = priority_target_;
      phase_elapsed_ = 0.0f;
    } else if (!phases_.empty()) {
      phase_ = (phase_ + 1) % static_cast<int>(phases_.size());
    }
  }
}

SignalState TrafficSignal::state(LaneId lane) const {
  const int index = phase_of(lane);
  if (index < 0) {
    return SignalState::Green;
  }
  if (index != phase_) {
    return SignalState::Red;
  }
  if (phase_elapsed_ < config_.green) {
    return SignalState::Green;
  }
  if (phase_elapsed_ < config_.green + config_.amber) {
    return SignalState::Amber;
  }
  return SignalState::Red;
}

float TrafficSignal::time_to_green(LaneId lane) const {
  const int target = phase_of(lane);
  if (target < 0 || phases_.empty()) {
    return 0.0f;
  }
  if (priority_active_) {
    return priority_phase_ == target ? 0.0f : priority_remaining_;
  }
  if (priority_pending_) {
    const float to_clearance_end = segment() - phase_elapsed_;
    return (priority_target_ == target) ? to_clearance_end
                                         : to_clearance_end + priority_remaining_;
  }

  const float total = segment();
  const int count = static_cast<int>(phases_.size());
  int current = phase_;
  float elapsed = phase_elapsed_;
  float waited = 0.0f;
  for (int i = 0; i < count; ++i) {
    if (current == target && elapsed < config_.green) {
      return waited;
    }
    waited += total - elapsed;
    elapsed = 0.0f;
    current = (current + 1) % count;
  }
  return waited;
}

void TrafficSignal::request_priority(LaneId lane) {
  const int index = phase_of(lane);
  if (index < 0) {
    return;
  }
  if (priority_active_ && priority_phase_ == index) {
    // Petición repetida del mismo eje ya en verde forzado: refresca el
    // hold, no lo acumula (si no, +priority_hold cada tick lo dispararía
    // sin límite real pese al tope de priority_max).
    priority_remaining_ = std::max(priority_remaining_, std::min(config_.priority_hold, config_.priority_max));
    return;
  }
  if (priority_pending_ && priority_target_ == index) {
    return;  // Ya en camino hacia ese eje: la petición no cambia nada.
  }
  if (priority_active_) {
    // Se pide otro eje mientras el actual sigue en su retén forzado: se
    // cede el retén ya (no hay que agotar `priority_remaining_`) para poder
    // cortar a ámbar y limpiar antes de dar paso al eje nuevo.
    priority_active_ = false;
  }
  priority_remaining_ = std::min(config_.priority_hold, config_.priority_max);
  if (phase_ == index && phase_elapsed_ < config_.green) {
    // Ya estaba en verde natural para ese eje: lo toma directo, sin pasar
    // por ámbar/todo-rojo (no hay ningún otro eje en verde que limpiar).
    priority_active_ = true;
    priority_phase_ = index;
    phase_elapsed_ = 0.0f;
    return;
  }
  // Otro eje está en verde: lo corta a ámbar ya mismo y deja que el resto
  // del segmento (ámbar + todo-rojo) termine de forma natural antes de
  // aterrizar en `index`; así nunca hay dos ejes en verde a la vez.
  priority_pending_ = true;
  priority_target_ = index;
  if (phase_elapsed_ < config_.green) {
    phase_elapsed_ = config_.green;
  }
}

bool TrafficSignal::priority_active() const { return priority_active_; }

float TrafficSignal::priority_remaining() const { return priority_remaining_; }

}  // namespace liberty::game
