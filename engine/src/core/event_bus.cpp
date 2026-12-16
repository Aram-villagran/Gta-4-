#include "liberty/core/event_bus.hpp"

#include <atomic>

#include "liberty/core/profile.hpp"

namespace liberty::core {

EventBus::~EventBus() {
  clear();
  release(dispatching_);
}

void EventBus::dispatch() {
  LIBERTY_ZONE_SCOPED("EventBus::dispatch");
  // Se reparte una cola local: si un handler publica, su evento no invalida el
  // iterador ni se descarta al vaciar la cola original.
  queue_.swap(dispatching_);
  for (const Envelope& envelope : dispatching_) {
    const auto it = handlers_.find(envelope.type);
    if (it == handlers_.end()) {
      continue;
    }
    const void* payload =
        envelope.heap != nullptr ? envelope.heap : envelope.storage;
    for (auto& handler : it->second) {
      handler(payload);
    }
  }
  release(dispatching_);
}

void EventBus::clear() { release(queue_); }

void EventBus::release(std::vector<Envelope>& queue) {
  for (Envelope& envelope : queue) {
    if (envelope.heap != nullptr) {
      envelope.destroy(envelope.heap);
      envelope.heap = nullptr;
    }
  }
  queue.clear();
}

std::size_t EventBus::next_type_id() {
  static std::atomic<std::size_t> counter{1};
  return counter.fetch_add(1, std::memory_order_relaxed);
}

}  // namespace liberty::core
