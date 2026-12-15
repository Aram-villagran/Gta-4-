# LIBERTY — Slice 12 Hardening, Scalability & Reliability Benchmarks

Consolidated verification baseline as of commit `6af971c` (incorporating PR #5 merge `6775bce` and Slice 12 packages 1–5A).

## 1. Suite & Frame Budget Summary

| Validation Suite | Result | Target / Budget | Notes |
| :--- | :--- | :--- | :--- |
| **CTest C++ (MSVC Release)** | **86 / 86 passed** | 100% pass | Includes drivetrain high-gear stop reset (`#76`) |
| **Godot `slice2_smoke.gd`** | **1202 / 1202 passed** | 0 failures | 0 flakiness after `RagdollSettleGuard` integration |
| **Godot `vehicle_bench.gd`** | **22 / 22 passed** | 22 / 22 | Preserves throttle, braking, drift ("el tacon") & reverse |
| **Godot `perf_bench.gd` (Physics CPU)** | **3.63 ms mean / 4.23 ms p95** | `<= 7.80 ms` | Meets 60 / 75 / 90 FPS CPU budgets |
| **Godot `perf_bench.gd` (Total Frame)** | **6.91 ms p95** | `<= 11.11 ms` (90 FPS) | Verified on integrated graphics target |

## 2. Traffic Scalability (`traffic_scale_probe.gd` — 120 ticks/sample)

Upgrading `LaneLeaderIndex` from $O(N^2)$ insertion sort to zero-allocation gap-shrinking **Comb Sort** ($O(N \log N)$ on preallocated `PackedInt32Array` / `PackedFloat32Array`) reduced `N = 200` tick latency by **~4.5x**:

| Active Vehicles (`N`) | Insertion Sort (`avg_tick_us`) | Comb Sort $O(N \log N)$ (`avg_tick_us`) | Speedup | Active LOD Caps (`FULL / SIMPLIFIED`) |
| :--- | :--- | :--- | :--- | :--- |
| **10** | 40.16 – 62.93 µs | **21.95 – 22.26 µs** | ~2.3x | 10 / 0 |
| **40** | 306.87 – 362.83 µs | **140.29 – 198.54 µs** | ~2.1x | 31 / 9 |
| **100** | 1,713.39 – 1,882.32 µs | **394.38 – 632.28 µs** | ~3.5x | 31 / 60 |
| **200** | 5,966.47 – 6,377.24 µs | **1,215.05 – 1,485.45 µs** | **~4.5x** | 31 / 60 (hard cap `40 / 60`) |

## 3. Slice 12 Architecture & Reliability Modules

- **Hardening (`ee76c03`)**:
  - `VehicleChainExplosion`: quadratic blast falloff with zero self-damage, preserving impulse and `_player_caused` attribution.
  - `MolotovTickGuard`: per-fire/per-tick collider deduplication preventing multi-shape double damage.
  - `WitnessCallState` & `NodeHealthGuard`: deterministic cleanup of failed dispatch state and safe `is_instance_valid` / `is_queued_for_deletion` lifecycle guards.
- **Traffic Scaling (`e9ffa96`, `0ab2252`)**:
  - `LaneLeaderIndex`: preallocated $O(N \log N)$ Comb Sort lane-leader solver with wrap-around support.
  - `TrafficLodTierSolver`: deterministic $O(1)$ LOD tiering with distance hysteresis (`55/62 m`, `130/142 m`, `240/255 m`) and hard active caps (`40 FULL + 60 SIMPLIFIED`).
  - `IntersectionApproachRegistry`: $O(1)$ per-axis approach tracking enforcing a mandatory `1.50 s` `ALL_RED_CLEARANCE` phase before emergency vehicle preemption.
- **Anti-Flake & Fuzzing (`6af971c`)**:
  - `AsyncConditionWaiter`, `DeterministicTestClock` & `RagdollSettleGuard`: frame-stepped physical rest verification (`slice8_ragdoll_rest.gd`), eliminating wall-clock timer flakiness.
  - `VehicleInputFuzzer` & `VehicleInvariantProbe`: deterministic 500-step adversarial input fuzzing verifying bounded speed, finite transforms, and rear-grip recovery.
  - `SoakLeakProbe`: baseline-delta object/node and static memory leak monitor.
