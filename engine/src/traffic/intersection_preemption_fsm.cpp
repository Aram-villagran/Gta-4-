#include "liberty/traffic/intersection_preemption_fsm.hpp"

#include <algorithm>
#include <cmath>

namespace liberty::traffic {

IntersectionPreemptionFsm::IntersectionPreemptionFsm(float clearance_sec) noexcept
    : clearance_duration_(std::max(0.25f, clearance_sec)) {}

void IntersectionPreemptionFsm::begin_tick() noexcept {
    ns_count_ = 0U;
    ew_count_ = 0U;
}

bool IntersectionPreemptionFsm::register_approach(
    std::uint32_t vehicle_id,
    RoadAxis axis) noexcept {
    if (axis == RoadAxis::NorthSouth) {
        if (ns_count_ >= kMaxApproachSlots) {
            return false;
        }
        ns_ids_[ns_count_++] = vehicle_id;
        return true;
    }
    if (ew_count_ >= kMaxApproachSlots) {
        return false;
    }
    ew_ids_[ew_count_++] = vehicle_id;
    return true;
}

void IntersectionPreemptionFsm::request_preemption(RoadAxis target_axis) noexcept {
    preempt_active_ = true;
    preempt_target_axis_ = target_axis;
    if (target_axis == RoadAxis::NorthSouth && phase_ == SignalPhase::NsGreen) {
        return;
    }
    if (target_axis == RoadAxis::EastWest && phase_ == SignalPhase::EwGreen) {
        return;
    }
    if (phase_ != SignalPhase::AllRedClearance) {
        phase_ = SignalPhase::AllRedClearance;
        phase_timer_ = clearance_duration_;
    }
}

void IntersectionPreemptionFsm::clear_preemption() noexcept {
    const bool was_active = preempt_active_;
    preempt_active_ = false;
    // Si la preempción se apaga mientras el eje prioritario seguía en verde
    // (no el eje por defecto NsGreen), la FSM debe volver a pasar por
    // AllRedClearance antes de reanudar el ciclo normal: nunca un salto
    // directo de EwGreen a NsGreen.
    if (was_active && phase_ == SignalPhase::EwGreen) {
        phase_ = SignalPhase::AllRedClearance;
        phase_timer_ = clearance_duration_;
    }
}

SignalPhase IntersectionPreemptionFsm::step(float delta_sec) noexcept {
    if (phase_ == SignalPhase::AllRedClearance) {
        phase_timer_ = std::max(0.0f, phase_timer_ - std::max(0.0f, delta_sec));
        if (phase_timer_ <= 0.0f) {
            phase_ = resolve_post_clearance_phase();
        }
    }
    return phase_;
}

SignalPhase IntersectionPreemptionFsm::evaluate_corridor_approaches(
    Vec2Xz intersection_pos,
    std::span<const EmergencyApproachSample> samples,
    float delta_sec,
    float preempt_radius_m) noexcept {
    const float radius = std::max(10.0f, preempt_radius_m);
    const float radius_sq = radius * radius;
    float best_dist_sq = radius_sq + 1.0f;
    bool found_priority = false;
    RoadAxis chosen_axis = RoadAxis::NorthSouth;

    for (const EmergencyApproachSample& sample : samples) {
        if (!sample.siren_active) {
            continue;
        }
        const float dx = intersection_pos.x - sample.position.x;
        const float dz = intersection_pos.z - sample.position.z;
        const float dist_sq = (dx * dx) + (dz * dz);
        if (dist_sq > radius_sq || dist_sq >= best_dist_sq) {
            continue;
        }
        const float fwd_len_sq =
            (sample.forward.x * sample.forward.x) + (sample.forward.z * sample.forward.z);
        if (fwd_len_sq <= 1e-6f) {
            continue;
        }
        const float inv_fwd = 1.0f / std::sqrt(fwd_len_sq);
        const float fx = sample.forward.x * inv_fwd;
        const float fz = sample.forward.z * inv_fwd;

        float alignment = 1.0f;
        if (dist_sq > 1e-4f) {
            const float inv_dist = 1.0f / std::sqrt(dist_sq);
            alignment = (fx * dx * inv_dist) + (fz * dz * inv_dist);
        }
        if (alignment >= kMinApproachAlignment) {
            best_dist_sq = dist_sq;
            chosen_axis = classify_axis(Vec2Xz{fx, fz});
            found_priority = true;
        }
    }

    if (found_priority) {
        request_preemption(chosen_axis);
    } else {
        clear_preemption();
    }
    return step(delta_sec);
}

RoadAxis IntersectionPreemptionFsm::classify_axis(Vec2Xz forward_xz) noexcept {
    if (std::abs(forward_xz.x) > std::abs(forward_xz.z)) {
        return RoadAxis::EastWest;
    }
    return RoadAxis::NorthSouth;
}

SignalPhase IntersectionPreemptionFsm::resolve_post_clearance_phase() const noexcept {
    if (preempt_active_) {
        return (preempt_target_axis_ == RoadAxis::NorthSouth)
            ? SignalPhase::NsGreen
            : SignalPhase::EwGreen;
    }
    return SignalPhase::NsGreen;
}

} // namespace liberty::traffic
