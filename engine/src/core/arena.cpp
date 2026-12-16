#include "liberty/core/arena.hpp"

#include <cstdint>
#include <new>

namespace liberty::core {

namespace {
constexpr std::size_t kBaseAlignment = 64;
}  // namespace

LinearArena::LinearArena(std::size_t capacity_bytes)
    : capacity_(capacity_bytes) {
  base_ = static_cast<std::byte*>(
      ::operator new(capacity_, std::align_val_t{kBaseAlignment}));
}

LinearArena::~LinearArena() {
  ::operator delete(base_, std::align_val_t{kBaseAlignment});
}

void* LinearArena::allocate(std::size_t size_bytes, std::size_t alignment) {
  if (size_bytes == 0) {
    return nullptr;
  }
  if (alignment == 0 || (alignment & (alignment - 1)) != 0) {
    return nullptr;
  }

  const std::uintptr_t raw =
      reinterpret_cast<std::uintptr_t>(base_) + offset_;
  const std::uintptr_t aligned =
      (raw + (alignment - 1)) & ~static_cast<std::uintptr_t>(alignment - 1);
  const std::size_t padding = aligned - raw;

  if (offset_ > capacity_ || padding > capacity_ - offset_) {
    return nullptr;
  }
  // Se compara en dos pasos para que una `size_bytes` enorme no desborde la
  // suma y dé por válida una reserva que no cabe.
  if (size_bytes > capacity_ - offset_ - padding) {
    return nullptr;
  }

  offset_ += padding + size_bytes;
  if (offset_ > high_water_mark_) {
    high_water_mark_ = offset_;
  }
  return reinterpret_cast<void*>(aligned);
}

void LinearArena::reset() noexcept { offset_ = 0; }

}  // namespace liberty::core
