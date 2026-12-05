#include "liberty/core/allocation_counter.hpp"

#include <atomic>
#include <cstddef>
#include <cstdlib>
#include <new>

#if defined(_MSC_VER)
#include <malloc.h>
#endif

namespace {

std::atomic<std::uint64_t> g_allocations{0};
std::atomic<std::uint64_t> g_deallocations{0};

void record_allocation() noexcept {
  g_allocations.fetch_add(1, std::memory_order_relaxed);
}

void record_deallocation() noexcept {
  g_deallocations.fetch_add(1, std::memory_order_relaxed);
}

void* allocate_plain(std::size_t size) {
  if (size == 0) {
    size = 1;
  }
  return std::malloc(size);
}

void* allocate_aligned(std::size_t size, std::size_t alignment) {
  if (size == 0) {
    size = 1;
  }
#if defined(_MSC_VER)
  return _aligned_malloc(size, alignment);
#else
  if (size % alignment != 0) {
    size += alignment - (size % alignment);
  }
  return std::aligned_alloc(alignment, size);
#endif
}

void free_aligned(void* pointer) noexcept {
#if defined(_MSC_VER)
  _aligned_free(pointer);
#else
  std::free(pointer);
#endif
}

}  // namespace

void* operator new(std::size_t size) {
  void* pointer = allocate_plain(size);
  if (pointer == nullptr) {
    throw std::bad_alloc();
  }
  record_allocation();
  return pointer;
}

void* operator new[](std::size_t size) { return ::operator new(size); }

void* operator new(std::size_t size, const std::nothrow_t&) noexcept {
  try {
    return ::operator new(size);
  } catch (...) {
    return nullptr;
  }
}

void* operator new[](std::size_t size, const std::nothrow_t& tag) noexcept {
  return ::operator new(size, tag);
}

void* operator new(std::size_t size, std::align_val_t alignment) {
  void* pointer = allocate_aligned(size, static_cast<std::size_t>(alignment));
  if (pointer == nullptr) {
    throw std::bad_alloc();
  }
  record_allocation();
  return pointer;
}

void* operator new[](std::size_t size, std::align_val_t alignment) {
  return ::operator new(size, alignment);
}

void* operator new(std::size_t size, std::align_val_t alignment,
                   const std::nothrow_t&) noexcept {
  try {
    return ::operator new(size, alignment);
  } catch (...) {
    return nullptr;
  }
}

void* operator new[](std::size_t size, std::align_val_t alignment,
                     const std::nothrow_t& tag) noexcept {
  return ::operator new(size, alignment, tag);
}

void operator delete(void* pointer) noexcept {
  if (pointer != nullptr) {
    record_deallocation();
    std::free(pointer);
  }
}

void operator delete[](void* pointer) noexcept { ::operator delete(pointer); }

void operator delete(void* pointer, std::size_t) noexcept {
  ::operator delete(pointer);
}

void operator delete[](void* pointer, std::size_t) noexcept {
  ::operator delete(pointer);
}

void operator delete(void* pointer, const std::nothrow_t&) noexcept {
  ::operator delete(pointer);
}

void operator delete[](void* pointer, const std::nothrow_t&) noexcept {
  ::operator delete(pointer);
}

void operator delete(void* pointer, std::align_val_t) noexcept {
  if (pointer != nullptr) {
    record_deallocation();
    free_aligned(pointer);
  }
}

void operator delete[](void* pointer, std::align_val_t alignment) noexcept {
  ::operator delete(pointer, alignment);
}

void operator delete(void* pointer, std::size_t,
                     std::align_val_t alignment) noexcept {
  ::operator delete(pointer, alignment);
}

void operator delete[](void* pointer, std::size_t,
                       std::align_val_t alignment) noexcept {
  ::operator delete(pointer, alignment);
}

void operator delete(void* pointer, std::align_val_t alignment,
                     const std::nothrow_t&) noexcept {
  ::operator delete(pointer, alignment);
}

void operator delete[](void* pointer, std::align_val_t alignment,
                       const std::nothrow_t&) noexcept {
  ::operator delete(pointer, alignment);
}

namespace liberty::core {

AllocationCounters allocation_counters() noexcept {
  return AllocationCounters{
      g_allocations.load(std::memory_order_relaxed),
      g_deallocations.load(std::memory_order_relaxed)};
}

AllocationProbe::AllocationProbe() noexcept : start_(allocation_counters()) {}

AllocationCounters AllocationProbe::delta() const noexcept {
  const AllocationCounters now = allocation_counters();
  return AllocationCounters{now.allocations - start_.allocations,
                            now.deallocations - start_.deallocations};
}

}  // namespace liberty::core
