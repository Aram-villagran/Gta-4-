#pragma once

/// Banco headless de P3.2: seguimiento de carril con el vehiculo real en la
/// manzana en cruz. Mide desviacion lateral maxima, tiempo hasta pasar al
/// carril siguiente, correccion de un desplazamiento inicial y respeto del
/// limite de velocidad. Devuelve 0 si todo queda dentro de la ventana; 2 si no.
int run_lane_metrics();
