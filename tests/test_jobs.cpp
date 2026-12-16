#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <atomic>
#include <numeric>
#include <stdexcept>
#include <thread>
#include <vector>

#include "liberty/core/job_system.hpp"

TEST_CASE("jobs: parallel_for cubre cada indice exactamente una vez",
          "[jobs]") {
  liberty::core::JobSystem jobs(3);
  const std::size_t count = 10000;
  std::vector<int> hits(count, 0);

  for (int iteration = 0; iteration < 10; ++iteration) {
    jobs.parallel_for(count, 64,
                      [&hits](std::size_t begin, std::size_t end) {
                        for (std::size_t i = begin; i < end; ++i) {
                          ++hits[i];
                        }
                      });
  }

  const int total = std::accumulate(hits.begin(), hits.end(), 0);
  REQUIRE(total == static_cast<int>(count) * 10);
  REQUIRE(*std::min_element(hits.begin(), hits.end()) == 10);
}

TEST_CASE("jobs: count cero no ejecuta nada", "[jobs]") {
  liberty::core::JobSystem jobs(2);
  int calls = 0;
  jobs.parallel_for(0, 1, [&calls](std::size_t, std::size_t) { ++calls; });
  REQUIRE(calls == 0);
}

TEST_CASE("jobs: grain mayor que count", "[jobs]") {
  liberty::core::JobSystem jobs(2);
  std::vector<int> hits(5, 0);
  jobs.parallel_for(5, 1024, [&hits](std::size_t begin, std::size_t end) {
    for (std::size_t i = begin; i < end; ++i) {
      ++hits[i];
    }
  });
  for (int hit : hits) {
    REQUIRE(hit == 1);
  }
}

TEST_CASE("jobs: propaga excepciones al llamante", "[jobs]") {
  liberty::core::JobSystem jobs(2);
  REQUIRE_THROWS_AS(
      jobs.parallel_for(10, 1,
                        [](std::size_t, std::size_t) {
                          throw std::runtime_error("boom");
                        }),
      std::runtime_error);
}

// Regresión: lotes pequeños y seguidos. Antes, un worker que despertaba tarde
// podía leer chunk_count_/body_ mientras el llamante publicaba el lote
// siguiente (carrera detectada por ThreadSanitizer) y repetir un bloque.
TEST_CASE("jobs: lotes consecutivos no se mezclan", "[jobs]") {
  liberty::core::JobSystem jobs(4);
  for (int iteration = 0; iteration < 20000; ++iteration) {
    const std::size_t count = 1 + static_cast<std::size_t>(iteration % 37);
    std::vector<int> hits(count, 0);
    jobs.parallel_for(count, 1, [&hits](std::size_t begin, std::size_t end) {
      for (std::size_t i = begin; i < end; ++i) {
        ++hits[i];
      }
    });
    REQUIRE(*std::min_element(hits.begin(), hits.end()) == 1);
    REQUIRE(*std::max_element(hits.begin(), hits.end()) == 1);
  }
}

TEST_CASE("jobs: el pool sigue usable tras una excepcion", "[jobs]") {
  liberty::core::JobSystem jobs(2);
  for (int iteration = 0; iteration < 200; ++iteration) {
    REQUIRE_THROWS_AS(
        jobs.parallel_for(10, 1,
                          [](std::size_t, std::size_t) {
                            throw std::runtime_error("boom");
                          }),
        std::runtime_error);
    std::vector<int> hits(8, 0);
    jobs.parallel_for(8, 1, [&hits](std::size_t begin, std::size_t end) {
      for (std::size_t i = begin; i < end; ++i) {
        ++hits[i];
      }
    });
    REQUIRE(std::accumulate(hits.begin(), hits.end(), 0) == 8);
  }
}

// Regresión: dos hilos que llamaban a parallel_for a la vez compartían `body_`,
// `total_` y `chunk_count_`, y un lote podía repetir o perder bloques del otro.
// El emisor se serializa con un mutex y cada lote visita sus índices una vez.
TEST_CASE("jobs: dos emisores concurrentes no mezclan lotes", "[jobs]") {
  liberty::core::JobSystem jobs(3);
  const std::size_t count = 2000;
  constexpr int kRounds = 200;
  std::atomic<int> rounds_done{0};
  std::atomic<int> mismatches{0};

  auto emitter = [&] {
    for (int round = 0; round < kRounds; ++round) {
      std::vector<int> hits(count, 0);
      jobs.parallel_for(count, 8, [&hits](std::size_t begin, std::size_t end) {
        for (std::size_t i = begin; i < end; ++i) {
          ++hits[i];
        }
      });
      for (const int hit : hits) {
        if (hit != 1) {
          mismatches.fetch_add(1, std::memory_order_relaxed);
        }
      }
      rounds_done.fetch_add(1, std::memory_order_relaxed);
    }
  };

  std::thread first(emitter);
  std::thread second(emitter);
  first.join();
  second.join();

  REQUIRE(mismatches.load() == 0);
  REQUIRE(rounds_done.load() == 2 * kRounds);
}
