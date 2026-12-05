#pragma once

#include <string_view>

namespace liberty::core {

enum class LogLevel { trace, info, warn, error };

/// Log con formato mínimo, seguro entre hilos. En release solo debería
/// usarse para errores; el camino caliente no debe formatear strings.
void log_message(LogLevel level, std::string_view message);

}  // namespace liberty::core
