#pragma once

/// Banco headless de P3.4: intersección semaforizada con fases fijas.
///
/// Escenario 1: ocho coches recorren un circuito de 1,5 km que pasa dos veces
/// por el cruce, una por el eje norte-sur y otra por el este-oeste, de modo
/// que cada vuelta cruza dos veces con fases distintas. Mide cruces totales,
/// cruces en rojo, espera media por cruce, separación mínima entre centros y
/// coste por paso.
/// Escenario 2: un vehículo de emergencia llega en rojo y pide preempción;
/// mide cuánto tarda su carril en tener verde y comprueba que no cruza en rojo.
/// Devuelve 0 si todo queda dentro de la ventana; 2 si no.
int run_signal_metrics();
