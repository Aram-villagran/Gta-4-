#pragma once

/// Recorrido headless de 30 minutos de cámara con colisión.
///
/// Devuelve 0 si no hubo penetraciones superiores a 5 cm; 3 en caso contrario.
int run_camera_stress();
