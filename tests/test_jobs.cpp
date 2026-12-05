#include <catch2/catch_test_macros.hpp>

#include <algorithm>
#include <numeric>
#include <stdexcept>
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
