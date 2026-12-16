#pragma once

#include <array>
#include <cstddef>
#include <cstdint>
#include <span>

namespace liberty::traffic {

enum class SignalPhase : std::uint8_t {
    NsGreen = 0,
    NsYellow = 1,
    AllRedClearance = 2,
    EwGreen = 3,
    EwYellow = 4
};

enum class RoadAxis : std::uint8_t {
    NorthSouth = 0,
    EastWest = 1
};

struct Vec2Xz {
    float x = 0.0f;
    float z = 0.0f;
};

struct EmergencyApproachSample {
    Vec2Xz position{};
    Vec2Xz forward{};
    bool siren_active = true;
};

class IntersectionPreemptionFsm {
public:
    static constexpr std::size_t kMaxApproachSlots = 32U;
    static constexpr float kDefaultClearanceSec = 1.50f;
    static constexpr float kDefaultPreemptRadiusM = 65.0f;
    static constexpr float kMinApproachAlignment = 0.35f;

    explicit IntersectionPreemptionFsm(float clearance_sec = kDefaultClearanceSec) noexcept;

    void begin_tick() noexcept;

    [[nodiscard]] bool register_approach(std::uint32_t vehicle_id, RoadAxis axis) noexcept;

    void request_preemption(RoadAxis target_axis) noexcept;
    void clear_preemption() noexcept;

    [[nodiscard]] SignalPhase step(float delta_sec) noexcept;

    [[nodiscard]] SignalPhase evaluate_corridor_approaches(
        Vec2Xz intersection_pos,
        std::span<const EmergencyApproachSample> samples,
        float delta_sec,
        float preempt_radius_m = kDefaultPreemptRadiusM) noexcept;

    [[nodiscard]] static RoadAxis classify_axis(Vec2Xz forward_xz) noexcept;

    [[nodiscard]] constexpr SignalPhase phase() const noexcept { return phase_; }

    [[nodiscard]] constexpr bool is_axis_green(RoadAxis axis) const noexcept {
        if (axis == RoadAxis::NorthSouth) {
            return phase_ == SignalPhase::NsGreen;
        }
        return phase_ == SignalPhase::EwGreen;
    }

    /// Eje que esta preempción está favoreciendo ahora mismo (válido solo si
    /// `preempt_active()` es verdadero). Es la autoridad que `TrafficFleet`
    /// debe consultar antes de pedirle verde a `TrafficSignal`: así nunca hay
    /// dos ejes compitiendo por el mismo semáforo en el mismo tick.
    [[nodiscard]] constexpr RoadAxis preempted_axis() const noexcept { return preempt_target_axis_; }
    [[nodiscard]] constexpr bool preempt_active() const noexcept { return preempt_active_; }

    [[nodiscard]] constexpr std::size_t approach_count(RoadAxis axis) const noexcept {
        return (axis == RoadAxis::NorthSouth) ? ns_count_ : ew_count_;
    }

private:
    [[nodiscard]] SignalPhase resolve_post_clearance_phase() const noexcept;

    SignalPhase phase_ = SignalPhase::NsGreen;
    float phase_timer_ = 0.0f;
    float clearance_duration_ = kDefaultClearanceSec;
    bool preempt_active_ = false;
    RoadAxis preempt_target_axis_ = RoadAxis::NorthSouth;
    std::size_t ns_count_ = 0U;
    std::size_t ew_count_ = 0U;
    std::array<std::uint32_t, kMaxApproachSlots> ns_ids_{};
    std::array<std::uint32_t, kMaxApproachSlots> ew_ids_{};
};

} // namespace liberty::traffic
