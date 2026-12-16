#pragma once

#include <atomic>
#include <condition_variable>
#include <cstddef>
#include <exception>
#include <functional>
#include <mutex>
#include <thread>
#include <vector>

namespace liberty::core {

/// Pool de hilos con `parallel_for` por lotes y barrera implícita.
///
/// Reglas:
/// - `body` debe ser seguro para ejecución concurrente. Cada índice de
///   [0, count) se visita exactamente una vez, por lo que escribir en
///   posiciones distintas es seguro y determinista.
/// - No se admite anidamiento (parallel_for dentro de parallel_for).
/// - Destruir el pool mientras hay un lote activo es un error del llamante.
class JobSystem {
 public:
  /// worker_count == 0 => hardware_concurrency - 1 (mínimo 1).
  explicit JobSystem(unsigned worker_count = 0);
  ~JobSystem();

  JobSystem(const JobSystem&) = delete;
  JobSystem& operator=(const JobSystem&) = delete;

  unsigned worker_count() const;

  /// Divide [0, count) en bloques de al menos `min_grain` y espera a que
  /// todos terminen. Las excepciones se propagan al hilo llamante.
  void parallel_for(
      std::size_t count, std::size_t min_grain,
      const std::function<void(std::size_t begin, std::size_t end)>& body);

 private:
  void worker_loop();
  void run_chunks();
  void record_error(std::exception_ptr error);

  std::vector<std::thread> workers_;

  // Serializa a los emisores: dos `parallel_for` concurrentes compartirían
  // `body_`, `total_` y `chunk_count_` y mezclarían bloques de dos lotes.
  std::mutex submit_mutex_;

  // Un solo mutex protege la publicación del lote, el conteo de workers
  // dentro de run_chunks() y la espera del llamante.
  std::mutex work_mutex_;
  std::condition_variable work_cv_;
  std::condition_variable done_cv_;
  bool stop_ = false;
  std::size_t generation_ = 0;
  // Workers que tomaron el lote actual y todavía están en run_chunks().
  // Sube con work_mutex_ tomado; baja sin lock y solo el último lo toma
  // para notificar.
  // parallel_for() no publica un lote nuevo hasta que vale 0, así ningún
  // worker atrasado lee los metadatos mientras se reescriben.
  std::atomic<std::size_t> active_workers_{0};

  // Metadatos del lote actual; se escriben con work_mutex_ tomado y solo
  // cuando active_workers_ == 0, y son constantes durante el lote.
  // `body_` apunta al callable del llamante (sin copia ni asignación); es
  // válido porque parallel_for() no regresa hasta que remaining_ == 0.
  const std::function<void(std::size_t, std::size_t)>* body_ = nullptr;
  std::size_t total_ = 0;
  std::size_t chunk_size_ = 0;
  std::size_t chunk_count_ = 0;
  std::atomic<std::size_t> next_chunk_{0};
  std::atomic<std::size_t> remaining_{0};

  std::mutex error_mutex_;
  std::exception_ptr first_error_;
};

}  // namespace liberty::core
