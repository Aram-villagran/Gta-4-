#include "liberty/core/job_system.hpp"

#include <algorithm>
#include <cstddef>
#include <thread>

#include "liberty/core/profile.hpp"

namespace liberty::core {

JobSystem::JobSystem(unsigned worker_count) {
  if (worker_count == 0) {
    const unsigned hardware = std::thread::hardware_concurrency();
    worker_count = hardware > 1 ? hardware - 1 : 1;
  }
  workers_.reserve(worker_count);
  for (unsigned i = 0; i < worker_count; ++i) {
    workers_.emplace_back([this] { worker_loop(); });
  }
}

JobSystem::~JobSystem() {
  {
    std::lock_guard<std::mutex> lock(work_mutex_);
    stop_ = true;
    ++generation_;
  }
  work_cv_.notify_all();
  for (auto& worker : workers_) {
    if (worker.joinable()) {
      worker.join();
    }
  }
}

unsigned JobSystem::worker_count() const {
  return static_cast<unsigned>(workers_.size());
}

void JobSystem::parallel_for(
    std::size_t count, std::size_t min_grain,
    const std::function<void(std::size_t, std::size_t)>& body) {
  LIBERTY_ZONE_SCOPED("JobSystem::parallel_for");
  if (count == 0) {
    return;
  }
  if (min_grain == 0) {
    min_grain = 1;
  }

  // Un único emisor a la vez: si dos hilos publican lotes a la vez, los
  // metadatos de uno pisan los del otro y se repiten o se pierden bloques.
  std::lock_guard<std::mutex> submit_lock(submit_mutex_);

  const std::size_t participants = workers_.size() + 1;  // incluye al llamante
  std::size_t chunk = (count + participants - 1) / participants;
  chunk = std::max(chunk, min_grain);
  const std::size_t chunks = (count + chunk - 1) / chunk;

  {
    std::lock_guard<std::mutex> lock(error_mutex_);
    first_error_ = nullptr;
  }
  {
    std::unique_lock<std::mutex> lock(work_mutex_);
    // Un worker que despertó tarde para el lote anterior puede seguir en
    // run_chunks() leyendo chunk_count_/total_. Esperar a que salga antes
    // de reescribir evita la carrera y que procese un bloque del lote nuevo
    // con metadatos viejos (bloque repetido o remaining_ descuadrado).
    done_cv_.wait(lock, [this] {
      return active_workers_.load(std::memory_order_acquire) == 0;
    });
    body_ = &body;
    total_ = count;
    chunk_size_ = chunk;
    chunk_count_ = chunks;
    next_chunk_.store(0, std::memory_order_relaxed);
    remaining_.store(chunks, std::memory_order_relaxed);
    ++generation_;
  }
  work_cv_.notify_all();

  // El llamante también trabaja: evita desperdiciar un núcleo y reduce latencia.
  run_chunks();

  {
    std::unique_lock<std::mutex> lock(work_mutex_);
    done_cv_.wait(lock, [this] {
      return remaining_.load(std::memory_order_acquire) == 0;
    });
    body_ = nullptr;
  }

  std::exception_ptr error;
  {
    std::lock_guard<std::mutex> lock(error_mutex_);
    error = first_error_;
  }
  if (error) {
    std::rethrow_exception(error);
  }
}

void JobSystem::worker_loop() {
  std::size_t seen_generation = 0;
  for (;;) {
    {
      std::unique_lock<std::mutex> lock(work_mutex_);
      work_cv_.wait(lock, [this, &seen_generation] {
        return stop_ || generation_ != seen_generation;
      });
      if (stop_) {
        return;
      }
      seen_generation = generation_;
      active_workers_.fetch_add(1, std::memory_order_relaxed);
    }
    run_chunks();
    if (active_workers_.fetch_sub(1, std::memory_order_acq_rel) == 1) {
      std::lock_guard<std::mutex> lock(work_mutex_);
      done_cv_.notify_all();
    }
  }
}

void JobSystem::run_chunks() {
  for (;;) {
    const std::size_t index =
        next_chunk_.fetch_add(1, std::memory_order_relaxed);
    if (index >= chunk_count_) {
      return;
    }
    const std::size_t begin = index * chunk_size_;
    const std::size_t end = std::min(begin + chunk_size_, total_);
    try {
      (*body_)(begin, end);
    } catch (...) {
      record_error(std::current_exception());
    }
    if (remaining_.fetch_sub(1, std::memory_order_acq_rel) == 1) {
      std::lock_guard<std::mutex> lock(work_mutex_);
      done_cv_.notify_all();
    }
  }
}

void JobSystem::record_error(std::exception_ptr error) {
  std::lock_guard<std::mutex> lock(error_mutex_);
  if (!first_error_) {
    first_error_ = error;
  }
}

}  // namespace liberty::core
