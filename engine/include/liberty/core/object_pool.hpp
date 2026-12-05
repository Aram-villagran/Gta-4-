#pragma once

#include <cstddef>
#include <optional>
#include <utility>

namespace liberty::core {

/// Pool de objetos de capacidad fija con lista de libres.
///
/// No es seguro entre hilos: cada pool pertenece a un hilo o a una fase.
/// destroy() localiza el objeto por comparación de puntero (O(N) en P0).
template <typename T, std::size_t Capacity>
class ObjectPool {
 public:
  ObjectPool() {
    // Orden de reutilización estable para reproducibilidad.
    for (std::size_t i = 0; i < Capacity; ++i) {
      free_list_[i] = Capacity - 1 - i;
    }
    free_count_ = Capacity;
  }

  template <typename... Args>
  T* create(Args&&... args) {
    if (free_count_ == 0) {
      return nullptr;
    }
    const std::size_t index = free_list_[--free_count_];
    slots_[index].emplace(std::forward<Args>(args)...);
    ++live_;
    return &*slots_[index];
  }

  void destroy(T* object) {
    if (object == nullptr) {
      return;
    }
    for (std::size_t i = 0; i < Capacity; ++i) {
      if (slots_[i].has_value() && &*slots_[i] == object) {
        slots_[i].reset();
        free_list_[free_count_++] = i;
        --live_;
        return;
      }
    }
  }

  std::size_t live() const { return live_; }
  static constexpr std::size_t capacity() { return Capacity; }

 private:
  std::optional<T> slots_[Capacity];
  std::size_t free_list_[Capacity] = {};
  std::size_t free_count_ = 0;
  std::size_t live_ = 0;
};

}  // namespace liberty::core
