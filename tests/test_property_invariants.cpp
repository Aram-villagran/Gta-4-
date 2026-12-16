#include <catch2/catch_test_macros.hpp>
#include <catch2/generators/catch_generators.hpp>

#include "liberty/traffic/intersection_preemption_fsm.hpp"
#include "liberty/traffic/traffic_lod_solver.hpp"

#include <cstdint>

using liberty::traffic::IntersectionPreemptionFsm;
using liberty::traffic::LodTier;
using liberty::traffic::RoadAxis;
using liberty::traffic::SignalPhase;
using liberty::traffic::TrafficLodSolver;

namespace {

[[nodiscard]] std::uint32_t next_pseudo_random(std::uint32_t& state) noexcept {
    state = (state * 1103515245U) + 12345U;
    return state >> 16U;
}

} // namespace

TEST_CASE("property: LOD budgets hold under pseudo-random fleets", "[traffic][property][p3.5]") {
    const std::uint32_t seed = GENERATE(101U, 202U, 303U, 404U, 505U);
    TrafficLodSolver solver;
    std::uint32_t state = seed;

    for (int frame = 0; frame < 30; ++frame) {
        solver.begin_frame(40U, 60U);
        REQUIRE(solver.full_budget() == 40U);
        REQUIRE(solver.simplified_budget() == 60U);
        std::uint32_t assigned_full = 0U;
        std::uint32_t assigned_simplified = 0U;
        for (int vehicle = 0; vehicle < 250; ++vehicle) {
            const float dist = static_cast<float>(next_pseudo_random(state) % 321U);
            const auto prev_tier =
                static_cast<LodTier>(next_pseudo_random(state) % 4U);
            const bool force_full = (next_pseudo_random(state) % 16U) == 0U;
            const LodTier tier = solver.evaluate_tier(dist, prev_tier, force_full);
            // Los presupuestos nunca se sobrepasan y el reparto se contabiliza
            // exactamente: una asignación no puede quedar sin cupo consumido.
            REQUIRE(solver.used_full() <= solver.full_budget());
            REQUIRE(solver.used_simplified() <= solver.simplified_budget());
            if (tier == LodTier::Full) {
                ++assigned_full;
            }
            if (tier == LodTier::Simplified) {
                ++assigned_simplified;
            }
            // La histeresis solo relaja el umbral de entrada; jamás se asigna
            // un nivel más cercano del que permite la distancia (force_full
            // es la única excepción, por diseño).
            if (!force_full && tier == LodTier::Full) {
                REQUIRE(dist <= 62.0f);
            } else if (!force_full && tier == LodTier::Simplified) {
                REQUIRE(dist <= 142.0f);
            } else if (!force_full && tier == LodTier::Interval) {
                REQUIRE(dist <= 255.0f);
            }
        }
        REQUIRE(assigned_full == solver.used_full());
        REQUIRE(assigned_simplified == solver.used_simplified());
        REQUIRE(assigned_full <= 40U);
        REQUIRE(assigned_simplified <= 60U);
    }
}

TEST_CASE("property: green axis switches only through timed ALL_RED_CLEARANCE",
          "[traffic][property][p3.4]") {
    const std::uint32_t seed = GENERATE(101U, 202U, 303U, 404U, 505U);
    IntersectionPreemptionFsm fsm(1.5f);
    std::uint32_t state = seed;

    int last_green_axis = 0;
    bool clearance_since_green = false;
    float clearance_elapsed = 0.0f;

    for (int step_idx = 0; step_idx < 500; ++step_idx) {
        const std::uint32_t roll = next_pseudo_random(state);
        if (roll % 3U == 0U) {
            fsm.request_preemption(RoadAxis::NorthSouth);
        } else if (roll % 3U == 1U) {
            fsm.request_preemption(RoadAxis::EastWest);
        } else if (roll % 7U == 0U) {
            fsm.clear_preemption();
        }
        const float delta =
            static_cast<float>(next_pseudo_random(state) % 21U) / 100.0f;

        const SignalPhase before = fsm.phase();
        const SignalPhase phase = fsm.step(delta);

        if (phase == SignalPhase::AllRedClearance && !clearance_since_green) {
            clearance_since_green = true;
            clearance_elapsed = 0.0f;
        }
        if (before == SignalPhase::AllRedClearance) {
            clearance_elapsed += delta;
        }
        if (before == SignalPhase::AllRedClearance && phase != SignalPhase::AllRedClearance) {
            REQUIRE(clearance_elapsed >= 1.49f);
            clearance_elapsed = 0.0f;
        }

        const bool both_green = fsm.is_axis_green(RoadAxis::NorthSouth) &&
                                fsm.is_axis_green(RoadAxis::EastWest);
        REQUIRE_FALSE(both_green);
        REQUIRE(fsm.is_axis_green(RoadAxis::NorthSouth) == (phase == SignalPhase::NsGreen));
        REQUIRE(fsm.is_axis_green(RoadAxis::EastWest) == (phase == SignalPhase::EwGreen));

        const int green_axis = (phase == SignalPhase::NsGreen) ? 0
            : (phase == SignalPhase::EwGreen) ? 1 : -1;
        if (green_axis >= 0) {
            if (green_axis != last_green_axis) {
                REQUIRE(clearance_since_green);
                last_green_axis = green_axis;
            }
            clearance_since_green = false;
        }
    }
}
