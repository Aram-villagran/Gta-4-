#pragma once

#include <cstdint>

namespace liberty::core {

/// Totales acumulados del proceso. Se actualizan desde los operadores
/// globales new/delete reemplazados en allocation_counter.cpp.
struct AllocationCounters {
  std::uint64_t allocations = 0;
  std::uint64_t deallocations = 0;
};

AllocationCounters allocation_counters() noexcept;

/// Mide las asignaciones realizadas entre su construcción y `delta()`.
/// No asigna memoria por sí misma y es válido en cualquier hilo.
class AllocationProbe {
 public:
  AllocationProbe() noexcept;
  AllocationCounters delta() const noexcept;

 private:
  AllocationCounters start_;
};

}  // namespace liberty::core
