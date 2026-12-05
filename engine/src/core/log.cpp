#include "liberty/core/log.hpp"

#include <cstdio>
#include <mutex>

namespace liberty::core {

namespace {

std::mutex g_log_mutex;

const char* level_name(LogLevel level) {
  switch (level) {
    case LogLevel::trace:
      return "TRACE";
    case LogLevel::info:
      return "INFO";
    case LogLevel::warn:
      return "WARN";
    case LogLevel::error:
      return "ERROR";
  }
  return "?";
}

}  // namespace

void log_message(LogLevel level, std::string_view message) {
  std::lock_guard<std::mutex> lock(g_log_mutex);
  std::FILE* stream =
      (level == LogLevel::warn || level == LogLevel::error) ? stderr : stdout;
  std::fprintf(stream, "[%s] %.*s\n", level_name(level),
               static_cast<int>(message.size()), message.data());
  std::fflush(stream);
}

}  // namespace liberty::core
