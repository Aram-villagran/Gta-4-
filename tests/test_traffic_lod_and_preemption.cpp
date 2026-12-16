#include <catch2/catch_test_macros.hpp>

#include "liberty/traffic/intersection_preemption_fsm.hpp"
#include "liberty/traffic/traffic_lod_solver.hpp"

#include <array>

using liberty::traffic::EmergencyApproachSample;
using liberty::traffic::IntersectionPreemptionFsm;
using liberty::traffic::LodTier;
using liberty::traffic::RoadAxis;
using liberty::traffic::SignalPhase;
using liberty::traffic::TrafficLodSolver;
using liberty::traffic::Vec2Xz;

TEST_CASE("TrafficLodSolver assigns distance tiers accurately", "[traffic][lod][p3.5]") {
    TrafficLodSolver solver;
    solver.begin_frame(40U, 60U);

    REQUIRE(solver.evaluate_tier(25.0f, LodTier::Data) == LodTier::Full);
    REQUIRE(solver.evaluate_tier(90.0f, LodTier::Data) == LodTier::Simplified);
    REQUIRE(solver.evaluate_tier(180.0f, LodTier::Data) == LodTier::Interval);
    REQUIRE(solver.evaluate_tier(300.0f, LodTier::Data) == LodTier::Data);
    REQUIRE(solver.used_full() == 1U);
    REQUIRE(solver.used_simplified() == 1U);
}

TEST_CASE("TrafficLodSolver applies hysteresis across tier boundaries", "[traffic][lod][p3.5]") {
    TrafficLodSolver solver;
    solver.begin_frame(40U, 60U);

    REQUIRE(solver.evaluate_tier(54.0f, LodTier::Simplified) == LodTier::Full);
    REQUIRE(solver.evaluate_tier(59.5f, LodTier::Full) == LodTier::Full);
    REQUIRE(solver.evaluate_tier(63.0f, LodTier::Full) == LodTier::Simplified);
    REQUIRE(solver.evaluate_tier(138.0f, LodTier::Simplified) == LodTier::Simplified);
    REQUIRE(solver.evaluate_tier(145.0f, LodTier::Simplified) == LodTier::Interval);
}

TEST_CASE("TrafficLodSolver enforces hard 40 FULL + 60 SIMPLIFIED budgets", "[traffic][lod][p3.5]") {
    TrafficLodSolver solver;
    solver.begin_frame(40U, 60U);

    for (std::uint32_t i = 0U; i < 150U; ++i) {
        const LodTier assigned = solver.evaluate_tier(15.0f, LodTier::Full);
        if (i < 40U) {
            REQUIRE(assigned == LodTier::Full);
        } else if (i < 100U) {
            REQUIRE(assigned == LodTier::Simplified);
        } else {
            REQUIRE(assigned == LodTier::Interval);
        }
    }
    REQUIRE(solver.used_full() == 40U);
    REQUIRE(solver.used_simplified() == 60U);
}

TEST_CASE("TrafficLodSolver force_full overrides distance threshold within budget", "[traffic][lod][p3.5]") {
    TrafficLodSolver solver;
    solver.begin_frame(2U, 2U);

    REQUIRE(solver.evaluate_tier(290.0f, LodTier::Data, true) == LodTier::Full);
    REQUIRE(solver.used_full() == 1U);
}

TEST_CASE("TrafficLodSolver throttles tick cadence deterministically", "[traffic][lod][p3.5]") {
    REQUIRE(TrafficLodSolver::should_step_tier(LodTier::Full, 1U, 0U));
    REQUIRE(TrafficLodSolver::should_step_tier(LodTier::Simplified, 3U, 1U));
    REQUIRE(TrafficLodSolver::should_step_tier(LodTier::Interval, 4U, 0U));
    REQUIRE_FALSE(TrafficLodSolver::should_step_tier(LodTier::Interval, 5U, 0U));
    REQUIRE(TrafficLodSolver::should_step_tier(LodTier::Data, 12U, 0U));
    REQUIRE_FALSE(TrafficLodSolver::should_step_tier(LodTier::Data, 13U, 0U));
}

TEST_CASE("IntersectionPreemptionFsm tracks per-axis approaches in O(1)", "[traffic][signal][p3.4]") {
    IntersectionPreemptionFsm fsm(1.5f);
    fsm.begin_tick();

    REQUIRE(fsm.register_approach(101U, RoadAxis::NorthSouth));
    REQUIRE(fsm.register_approach(102U, RoadAxis::NorthSouth));
    REQUIRE(fsm.register_approach(201U, RoadAxis::EastWest));
    REQUIRE(fsm.approach_count(RoadAxis::NorthSouth) == 2U);
    REQUIRE(fsm.approach_count(RoadAxis::EastWest) == 1U);

    fsm.begin_tick();
    REQUIRE(fsm.approach_count(RoadAxis::NorthSouth) == 0U);
    REQUIRE(fsm.approach_count(RoadAxis::EastWest) == 0U);
}

TEST_CASE("IntersectionPreemptionFsm enforces mandatory ALL_RED_CLEARANCE", "[traffic][signal][p3.4]") {
    IntersectionPreemptionFsm fsm(1.5f);
    REQUIRE(fsm.is_axis_green(RoadAxis::NorthSouth));

    fsm.request_preemption(RoadAxis::EastWest);
    REQUIRE(fsm.phase() == SignalPhase::AllRedClearance);
    REQUIRE_FALSE(fsm.is_axis_green(RoadAxis::NorthSouth));
    REQUIRE_FALSE(fsm.is_axis_green(RoadAxis::EastWest));

    REQUIRE(fsm.step(0.8f) == SignalPhase::AllRedClearance);
    REQUIRE(fsm.step(0.8f) == SignalPhase::EwGreen);
    REQUIRE(fsm.is_axis_green(RoadAxis::EastWest));
}

TEST_CASE("IntersectionPreemptionFsm avoids redundant clearance when axis already green", "[traffic][signal][p3.4]") {
    IntersectionPreemptionFsm fsm(1.5f);
    fsm.request_preemption(RoadAxis::NorthSouth);
    REQUIRE(fsm.phase() == SignalPhase::NsGreen);
    REQUIRE(fsm.is_axis_green(RoadAxis::NorthSouth));
}

TEST_CASE("IntersectionPreemptionFsm forces ALL_RED_CLEARANCE when preemption ends off-axis", "[traffic][signal][p3.4]") {
    IntersectionPreemptionFsm fsm(1.5f);
    fsm.request_preemption(RoadAxis::EastWest);
    REQUIRE(fsm.step(1.6f) == SignalPhase::EwGreen);

    // La emergencia se va (sample_count == 0 -> clear_preemption): no debe
    // saltar directo de EwGreen a NsGreen, tiene que volver a pasar por
    // ALL_RED_CLEARANCE.
    fsm.clear_preemption();
    REQUIRE(fsm.phase() == SignalPhase::AllRedClearance);
    REQUIRE(fsm.step(1.6f) == SignalPhase::NsGreen);
}

TEST_CASE("IntersectionPreemptionFsm resolves simultaneous emergencies on both axes to one winner", "[traffic][signal][p3.4]") {
    IntersectionPreemptionFsm fsm(1.5f);
    const Vec2Xz crossing{0.0f, 0.0f};
    // Dos emergencias a la vez, una por eje; la este-oeste está más cerca (la
    // FSM arranca en NsGreen, así que solo esta fuerza una transición real).
    const std::array<EmergencyApproachSample, 2> both_axes{{
        {Vec2Xz{20.0f, 0.0f}, Vec2Xz{-1.0f, 0.0f}, true},   // 20 m, este-oeste
        {Vec2Xz{0.0f, 40.0f}, Vec2Xz{0.0f, -1.0f}, true}    // 40 m, norte-sur
    }};
    REQUIRE(fsm.evaluate_corridor_approaches(crossing, both_axes, 0.1f) == SignalPhase::AllRedClearance);
    // El ganador es el eje más cercano (este-oeste), y la preempción queda
    // activa a su favor: no hay dos ejes compitiendo.
    REQUIRE(fsm.preempt_active());
    REQUIRE(fsm.preempted_axis() == RoadAxis::EastWest);
    REQUIRE(fsm.step(1.6f) == SignalPhase::EwGreen);
    REQUIRE(fsm.is_axis_green(RoadAxis::EastWest));
    REQUIRE_FALSE(fsm.is_axis_green(RoadAxis::NorthSouth));
}

TEST_CASE("IntersectionPreemptionFsm evaluates corridor samples by radius and alignment", "[traffic][signal][p3.4]") {
    IntersectionPreemptionFsm fsm(1.5f);
    const Vec2Xz crossing{100.0f, 100.0f};

    const std::array<EmergencyApproachSample, 2> ignored_samples{{
        {Vec2Xz{20.0f, 100.0f}, Vec2Xz{1.0f, 0.0f}, true},   // 80m away (> 65m)
        {Vec2Xz{120.0f, 100.0f}, Vec2Xz{1.0f, 0.0f}, true}   // moving away from crossing
    }};
    REQUIRE(fsm.evaluate_corridor_approaches(crossing, ignored_samples, 0.1f) == SignalPhase::NsGreen);

    const std::array<EmergencyApproachSample, 1> valid_sample{{
        {Vec2Xz{60.0f, 100.0f}, Vec2Xz{1.0f, 0.0f}, true}
    }};
    REQUIRE(fsm.evaluate_corridor_approaches(crossing, valid_sample, 0.5f) == SignalPhase::AllRedClearance);
    REQUIRE(fsm.evaluate_corridor_approaches(crossing, valid_sample, 1.1f) == SignalPhase::EwGreen);
}

TEST_CASE("Combined P3.4 and P3.5 scale tick runs deterministically for 200 vehicles", "[traffic][scale][m2]") {
    TrafficLodSolver lod;
    IntersectionPreemptionFsm fsm(1.5f);
    lod.begin_frame(40U, 60U);
    fsm.begin_tick();

    std::uint32_t stepped_count = 0U;
    for (std::uint32_t i = 0U; i < 200U; ++i) {
        // Distance bands saturate both budgets: 80 FULL-desired, then
        // 80 SIMPLIFIED-desired, then DATA for the remaining vehicles.
        const float dist = (i < 80U) ? 10.0f : ((i < 160U) ? 100.0f : 300.0f);
        const LodTier tier = lod.evaluate_tier(dist, LodTier::Simplified, false);
        if (TrafficLodSolver::should_step_tier(tier, 4U, i)) {
            ++stepped_count;
        }
        if (tier == LodTier::Full) {
            const RoadAxis axis = (i % 2U == 0U) ? RoadAxis::NorthSouth : RoadAxis::EastWest;
            static_cast<void>(fsm.register_approach(i, axis));
        }
    }

    REQUIRE(lod.used_full() == 40U);
    REQUIRE(lod.used_simplified() == 60U);
    // Cálculo exacto con tick_index 4: 80 coches en FULL/SIMPLIFIED siempre
    // entran; los 20 siguientes agotan el presupuesto SIMPLIFIED y caen a
    // INTERVAL (15 de 60 por i%4==0) y los 40 últimos a DATA (3 por i%12==8).
    REQUIRE(stepped_count == 118U);
    REQUIRE(fsm.approach_count(RoadAxis::NorthSouth) == 20U);
    REQUIRE(fsm.approach_count(RoadAxis::EastWest) == 20U);
}
