#pragma once

#include <cstdint>

namespace liberty::traffic {

enum class LodTier : std::uint8_t {
    Full = 0,
    Simplified = 1,
    Interval = 2,
    Data = 3
};

struct LodThresholds {
    float full_enter_m = 55.0f;
    float full_exit_m = 62.0f;
    float simplified_enter_m = 130.0f;
    float simplified_exit_m = 142.0f;
    float interval_enter_m = 240.0f;
    float interval_exit_m = 255.0f;
};

class TrafficLodSolver {
public:
    static constexpr std::uint32_t kDefaultFullBudget = 40U;
    static constexpr std::uint32_t kDefaultSimplifiedBudget = 60U;
    static constexpr std::uint32_t kIntervalCadenceMod = 4U;
    static constexpr std::uint32_t kDataCadenceMod = 12U;

    constexpr TrafficLodSolver() noexcept = default;
    explicit constexpr TrafficLodSolver(const LodThresholds& thresholds) noexcept
        : thresholds_(thresholds) {}

    void begin_frame(
        std::uint32_t full_cap = kDefaultFullBudget,
        std::uint32_t simplified_cap = kDefaultSimplifiedBudget) noexcept;

    [[nodiscard]] LodTier evaluate_tier(
        float distance_m,
        LodTier prev_tier,
        bool force_full = false) noexcept;

    [[nodiscard]] static constexpr bool should_step_tier(
        LodTier tier,
        std::uint32_t tick_index,
        std::uint32_t slot_index) noexcept {
        if (tier == LodTier::Full || tier == LodTier::Simplified) {
            return true;
        }
        const std::uint32_t phase = tick_index + slot_index;
        if (tier == LodTier::Interval) {
            return (phase % kIntervalCadenceMod) == 0U;
        }
        return (phase % kDataCadenceMod) == 0U;
    }

    [[nodiscard]] constexpr std::uint32_t used_full() const noexcept { return used_full_; }
    [[nodiscard]] constexpr std::uint32_t used_simplified() const noexcept { return used_simplified_; }
    [[nodiscard]] constexpr std::uint32_t full_budget() const noexcept { return max_full_budget_; }
    [[nodiscard]] constexpr std::uint32_t simplified_budget() const noexcept { return max_simplified_budget_; }

private:
    [[nodiscard]] LodTier compute_desired_tier(
        float distance_m,
        LodTier prev_tier,
        bool force_full) const noexcept;

    LodThresholds thresholds_{};
    std::uint32_t max_full_budget_ = kDefaultFullBudget;
    std::uint32_t max_simplified_budget_ = kDefaultSimplifiedBudget;
    std::uint32_t used_full_ = 0U;
    std::uint32_t used_simplified_ = 0U;
};

} // namespace liberty::traffic
