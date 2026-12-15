#include "liberty/traffic/traffic_lod_solver.hpp"

#include <algorithm>

namespace liberty::traffic {

void TrafficLodSolver::begin_frame(
    std::uint32_t full_cap,
    std::uint32_t simplified_cap) noexcept {
    max_full_budget_ = std::max<std::uint32_t>(1U, full_cap);
    max_simplified_budget_ = simplified_cap;
    used_full_ = 0U;
    used_simplified_ = 0U;
}

LodTier TrafficLodSolver::evaluate_tier(
    float distance_m,
    LodTier prev_tier,
    bool force_full) noexcept {
    LodTier desired = compute_desired_tier(distance_m, prev_tier, force_full);
    if (desired == LodTier::Full) {
        if (used_full_ < max_full_budget_) {
            ++used_full_;
            return LodTier::Full;
        }
        desired = LodTier::Simplified;
    }
    if (desired == LodTier::Simplified) {
        if (used_simplified_ < max_simplified_budget_) {
            ++used_simplified_;
            return LodTier::Simplified;
        }
        return LodTier::Interval;
    }
    return desired;
}

LodTier TrafficLodSolver::compute_desired_tier(
    float distance_m,
    LodTier prev_tier,
    bool force_full) const noexcept {
    if (force_full) {
        return LodTier::Full;
    }
    const float full_limit = (prev_tier == LodTier::Full)
        ? thresholds_.full_exit_m
        : thresholds_.full_enter_m;
    if (distance_m <= full_limit) {
        return LodTier::Full;
    }
    const bool was_simplified_or_closer =
        static_cast<std::uint8_t>(prev_tier) <= static_cast<std::uint8_t>(LodTier::Simplified);
    const float simp_limit = was_simplified_or_closer
        ? thresholds_.simplified_exit_m
        : thresholds_.simplified_enter_m;
    if (distance_m <= simp_limit) {
        return LodTier::Simplified;
    }
    const bool was_interval_or_closer =
        static_cast<std::uint8_t>(prev_tier) <= static_cast<std::uint8_t>(LodTier::Interval);
    const float int_limit = was_interval_or_closer
        ? thresholds_.interval_exit_m
        : thresholds_.interval_enter_m;
    if (distance_m <= int_limit) {
        return LodTier::Interval;
    }
    return LodTier::Data;
}

} // namespace liberty::traffic
