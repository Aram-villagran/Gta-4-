#pragma once

#include <cstddef>
#include <cstdint>

namespace liberty::core {

/// Arena lineal de memoria: asignaciones O(1), liberación global con reset().
///
/// Pensada para datos de vida corta y por fase (frame, paso de simulación,
/// carga de celda). No libera memoria individualmente.
class LinearArena {
 public:
  explicit LinearArena(std::size_t capacity_bytes);
  ~LinearArena();

  LinearArena(const LinearArena&) = delete;
  LinearArena& operator=(const LinearArena&) = delete;

  /// Devuelve nullptr si no hay espacio o la alineación no es potencia de 2.
  [[nodiscard]] void* allocate(
      std::size_t size_bytes,
      std::size_t alignment = alignof(std::max_align_t));

  void reset() noexcept;

  std::size_t used() const noexcept { return offset_; }
  std::size_t capacity() const noexcept { return capacity_; }
  std::size_t high_water_mark() const noexcept { return high_water_mark_; }

 private:
  std::byte* base_ = nullptr;
  std::size_t capacity_ = 0;
  std::size_t offset_ = 0;
  std::size_t high_water_mark_ = 0;
};

}  // namespace liberty::core
