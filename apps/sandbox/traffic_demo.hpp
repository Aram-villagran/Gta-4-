#pragma once

/// Banco headless de P3.3: flota de vehículos IA sobre la red de carriles.
///
/// Ejecuta dos escenarios de 10 minutos simulados: veinte coches en una recta
/// larga (convergencia de la separación) y veinte coches en el anillo (flujo
/// continuo con giros). Informa separación mínima entre centros, oscilación de
/// la separación en régimen, velocidad media y cambios de carril. Devuelve 0 si
/// todo queda dentro de la ventana; 2 si no.
int run_traffic_metrics();
