#pragma once

/// Vista cenital de depuracion de Block 01: calle, aceras, fachadas, coche,
/// jugador, dos peatones y la camara activa.
///
/// Controles: flechas o WASD para moverte a pie, E para entrar o salir del
/// coche (acelerador, freno y direccion con las mismas teclas al conducir) y
/// ESC para cerrar. `auto_close_seconds > 0` cierra la ventana pasado ese
/// tiempo.
///
/// Devuelve 0 al cerrar con normalidad y 1 si falla la inicializacion de SDL.
int run_block01_demo(int auto_close_seconds);

/// Variante sin ventana: mide aceleracion, paso junto al peaton que cruza y
/// reaparicion del jugador al salir. Devuelve 0 si todo queda dentro de los
/// umbrales de TESTING y 2 en caso contrario.
int run_block01_metrics();
