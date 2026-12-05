#pragma once

/// Escena visual minima con fisica en vista cenital 2D: suelo, pared, cajas
/// dinamicas y una esfera, dibujados con SDL3 sobre PhysicsWorld.
///
/// `auto_close_seconds > 0` cierra la ventana pasado ese tiempo; con un valor
/// menor o igual a cero se ejecuta hasta SDL_EVENT_QUIT o la tecla ESC.
/// Devuelve 0 al cerrar con normalidad y 1 si falla la inicializacion de SDL.
int run_scene_demo(int auto_close_seconds);
