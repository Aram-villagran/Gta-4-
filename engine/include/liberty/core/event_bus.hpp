#pragma once

#include <cstddef>
#include <cstring>
#include <functional>
#include <type_traits>
#include <unordered_map>
#include <utility>
#include <vector>

namespace liberty::core {

/// Bus de eventos tipado con entrega diferida y orden determinista.
///
/// - `publish` encola; `dispatch` entrega en orden FIFO de publicación y,
///   para cada evento, en orden de suscripción.
/// - Los eventos pequeños (<= 64 bytes, alineación <= 16) se guardan en línea
///   sin asignación; los grandes usan heap.
/// - No es seguro publicar desde un handler ni suscribirse durante dispatch.
class EventBus {
 public:
  static constexpr std::size_t inline_size = 64;

  EventBus() = default;
  ~EventBus();

  EventBus(const EventBus&) = delete;
  EventBus& operator=(const EventBus&) = delete;

  template <typename Event, typename Handler>
  void subscribe(Handler&& handler) {
    static_assert(std::is_invocable_v<Handler&, const Event&>,
                  "El handler debe aceptar const Event&");
    handlers_[type_id<Event>()].emplace_back(
        [fn = std::forward<Handler>(handler)](const void* payload) mutable {
          fn(*static_cast<const Event*>(payload));
        });
  }

  template <typename Event>
  void publish(const Event& event) {
    Envelope envelope{};
    envelope.type = type_id<Event>();
    envelope.size = sizeof(Event);
    // memcpy solo es válido para tipos trivialmente copiables, y el
    // almacenamiento inline nunca llama al destructor: los demás tipos van
    // al heap con copia y destrucción reales.
    if constexpr (sizeof(Event) <= inline_size && alignof(Event) <= 16 &&
                  std::is_trivially_copyable_v<Event> &&
                  std::is_trivially_destructible_v<Event>) {
      std::memcpy(envelope.storage, &event, sizeof(Event));
    } else {
      envelope.heap = new Event(event);
      envelope.destroy = [](void* pointer) {
        delete static_cast<Event*>(pointer);
      };
    }
    queue_.push_back(envelope);
  }

  /// Entrega todos los eventos pendientes y vacía la cola.
  void dispatch();

  /// Descarta los eventos pendientes liberando lo que corresponda.
  void clear();

  std::size_t pending() const { return queue_.size(); }

  /// Reserva capacidad para la cola pendiente. Llamar antes del bucle de
  /// simulación evita asignaciones durante `publish`.
  void reserve_pending(std::size_t capacity) { queue_.reserve(capacity); }

 private:
  struct Envelope {
    std::size_t type = 0;
    std::size_t size = 0;
    alignas(16) unsigned char storage[inline_size] = {};
    void* heap = nullptr;
    void (*destroy)(void*) = nullptr;
  };

  template <typename Event>
  static std::size_t type_id() {
    static const std::size_t id = next_type_id();
    return id;
  }
  static std::size_t next_type_id();

  std::vector<Envelope> queue_;
  std::unordered_map<std::size_t,
                     std::vector<std::function<void(const void*)>>>
      handlers_;
};

}  // namespace liberty::core
