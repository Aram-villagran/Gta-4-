#pragma once

// Macros de instrumentación. Si Tracy no está disponible en el build, se
// convierten en no-ops para no ensuciar el código de instrumentación.

#ifdef LIBERTY_HAS_TRACY

#include <tracy/Tracy.hpp>

#define LIBERTY_ZONE_SCOPED(name) ZoneScopedN(name)
#define LIBERTY_FRAME_MARK() FrameMark

#else

#define LIBERTY_ZONE_SCOPED(name) \
  do {                            \
  } while (0)
#define LIBERTY_FRAME_MARK() \
  do {                       \
  } while (0)

#endif
