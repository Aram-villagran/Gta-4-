#pragma once

/// Banco headless del vehículo: asentamiento, 0–100 km/h y frenada desde
/// 50 km/h. Devuelve 0 si se alcanzan los objetivos de diseño; 2 si no.
int run_vehicle_demo();

/// Choque contra una pared con el aviso de contactos real de Jolt: comprueba
/// que el impacto se traduce en daño por zonas. Devuelve 0 si hay daño; 2 si no.
int run_vehicle_damage_demo();
