#include "liberty/core/event_bus.hpp"

#include <atomic>

#include "liberty/core/profile.hpp"

namespace liberty::core {

EventBus::~EventBus() { clear(); }

void EventBus::dispatch() {
  LIBERTY_ZONE_SCOPED("EventBus::dispatch");
  for (const Envelope& envelope : queue_) {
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
  clear();
}

void EventBus::clear() {
  for (Envelope& envelope : queue_) {
    if (envelope.heap != nullptr) {
      envelope.destroy(envelope.heap);
      envelope.heap = nullptr;
    }
  }
  queue_.clear();
}

std::size_t EventBus::next_type_id() {
  static std::atomic<std::size_t> counter{1};
  return counter.fetch_add(1, std::memory_order_relaxed);
}

}  // namespace liberty::core
