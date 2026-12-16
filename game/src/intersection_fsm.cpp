#include "liberty/game/intersection_fsm.hpp"

#include <algorithm>
#include <cmath>
#include <limits>

namespace liberty::game {

namespace {

constexpr float kNoLimit = std::numeric_limits<float>::max();

}  // namespace

IntersectionFsm::IntersectionFsm(const TrafficSignal* signal,
                                 const IntersectionFsmConfig& config)
    : signal_(signal), config_(config) {}

float IntersectionFsm::update(const RoadNetwork& network, LaneId lane,
                              float progress, float speed, float /*dt*/) {
  if (!bound_) {
    lane_ = lane;
    bound_ = true;
  } else if (lane != lane_) {
    // El vehículo ha superado el final del carril anterior: acaba de cruzar la
    // línea, con el color que tuviera en el paso previo.
    if (last_controlled_) {
      ++crossings_;
      if (violation_pending_) {
        ++red_crossings_;
      }
    }
    lane_ = lane;
    state_ = IntersectionState::Approach;
    committed_ = SignalState::Green;
    violation_pending_ = false;
    stop_committed_ = false;
  }

  if (signal_ == nullptr || !signal_->controls(lane)) {
    last_controlled_ = false;
    violation_pending_ = false;
    state_ = IntersectionState::Exit;
    return kNoLimit;
  }

  const Lane& current = network.lane(lane);
  const float remaining = std::max(current.length - progress, 0.0f);
  // La línea de parada está antes del final del carril (semiancho del cruce) y
  // se mide hasta el morro, no hasta el centro: el coche espera entero fuera de
  // la caja del cruce y no invade el paso transversal.
  const float standoff =
      config_.stop_line_offset + config_.front_offset + config_.stop_margin;
  const float gap = std::max(remaining - standoff, 0.0f);
  // El morro sigue antes de la línea de parada: el coche no ha entrado aún en
  // la caja del cruce, aunque el semáforo ya no le diera distancia para frenar.
  const bool before_line =
      remaining > config_.stop_line_offset + config_.front_offset;
  const SignalState color = signal_->state(lane);
  last_controlled_ = true;

  // Distancia necesaria para detenerse sin brusquedad.
  const float stop_distance = speed * speed / (2.0f * config_.decel);
  const bool can_stop = gap > stop_distance;

  if (color == SignalState::Green) {
    if (can_stop) {
      state_ = IntersectionState::Approach;
    } else {
      // Ya está en la zona de cruce: se compromete con el verde que tiene.
      state_ = IntersectionState::Cross;
      committed_ = SignalState::Green;
    }
    violation_pending_ = false;
    stop_committed_ = false;
    return kNoLimit;
  }

  if (state_ == IntersectionState::Cross) {
    // Se comprometió con verde o ámbar antes de que cambiara el color: termina
    // de cruzar y no cuenta como violación. Si un líder lo ha detenido antes
    // de la línea, no ha invadido el cruce: deja de estar comprometido y
    // vuelve a esperar, para no colarse cuando el líder arranque en rojo.
    if (before_line && speed <= config_.stop_speed) {
      state_ = IntersectionState::Wait;
      violation_pending_ = color == SignalState::Red;
      stop_committed_ = true;
      return 0.0f;
    }
    violation_pending_ = false;
    return kNoLimit;
  }

  if (can_stop) {
    state_ = IntersectionState::Approach;
    violation_pending_ = color == SignalState::Red;
    stop_committed_ = true;
    return kNoLimit;
  }

  if (color == SignalState::Amber && stop_committed_) {
    // Vio el ámbar con distancia para detenerse: frena hasta la línea en
    // lugar de comprometerse a cruzar cuando se le acaba el margen.
    violation_pending_ = false;
    if (speed <= config_.stop_speed) {
      state_ = IntersectionState::Wait;
      return 0.0f;
    }
    state_ = IntersectionState::Approach;
    return std::sqrt(2.0f * config_.decel * gap);
  }

  if (color == SignalState::Amber) {
    // Dilema del ámbar: sin distancia para detenerse, cruza.
    state_ = IntersectionState::Cross;
    committed_ = SignalState::Amber;
    violation_pending_ = false;
    return kNoLimit;
  }

  // Rojo y demasiado cerca para detenerse con comodidad: frena al máximo. Si
  // llega a cruzar en este estado, se contabiliza como violación.
  violation_pending_ = true;
  if (speed <= config_.stop_speed) {
    state_ = IntersectionState::Wait;
    return 0.0f;
  }
  state_ = IntersectionState::Approach;
  return std::sqrt(2.0f * config_.decel * gap);
}

IntersectionState IntersectionFsm::state() const { return state_; }

std::size_t IntersectionFsm::crossings() const { return crossings_; }

std::size_t IntersectionFsm::red_crossings() const { return red_crossings_; }

const TrafficSignal* IntersectionFsm::signal() const { return signal_; }

}  // namespace liberty::game
