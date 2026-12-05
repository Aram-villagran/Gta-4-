# TESTING — Estrategia y escenarios

> Regla: un sistema no está terminado porque funciona una vez. Está terminado cuando sus escenarios pasan de forma reproducible y sus métricas están dentro de presupuesto.

## 1. Pirámide

| Nivel | Qué prueba | Herramienta | Frecuencia |
|---|---|---|---|
| Unitarias | Matemáticas, modelos, serialización, ECS | Catch2 | Cada commit |
| Integración | Interacción entre dos o más subsistemas | Arnés propio | Cada commit / nightly |
| Escenarios de comportamiento | El mundo completo en condiciones controladas | Ejecutor determinista con semilla | Nightly |
| Rendimiento | Presupuestos de frame, sim, memoria y streaming | Tracy + benchmarks | Nightly y antes de cada gate |
| Regresión | Comparación con resultados históricos | Golden hashes y métricas | Cada PR |

## 2. Arnés determinista

- Escenario declarativo: mundo, entidades, semilla, secuencia de entradas, duración.
- Ejecución a paso fijo; sin reloj de pared.
- Salida: hash de estado a intervalos, métricas y trazas de eventos.
- Comparación contra un resultado de referencia almacenado.

## 3. Catálogo de escenarios (Módulo 49)

| ID | Escenario | Mide | Umbral inicial |
|---|---|---|---|
| S-01 | Vehículo en calle recta | Velocidad, consumo, estabilidad | Curva del modelo ±5 % |
| S-02 | Frenada ante obstáculo | Distancia, tiempo, respuesta | 50 km/h → 12 m ±1 |
| S-03 | Colisión vehículo-vehículo | Impulsos, daño, eventos | Sin penetración; daño monótono |
| S-04 | Peatón cruza avenida | Tiempo, evitación, semáforo | ≥ 95/100 semillas |
| S-05 | Vehículo golpea peatón | Ragdoll, restitución, eventos | Sin atravesar geometría |
| S-06 | Peatón recupera equilibrio | Ángulos, tiempo de recuperación | Según fase (ver §4) |
| S-07 | Testigo presencia delito | Detección, decisión, denuncia | Tiempo registrado y reproducible |
| S-08 | Policía recibe denuncia | Asignación, ruta, llegada | Sin aparición instantánea |
| S-09 | Patrulla persigue | Seguimiento, frenada, colisiones | Sin colisión no resuelta |
| S-10 | Jugador entra a edificio | Transición exterior/interior | Sin discontinuidad de estado |
| S-11 | Conducción a otro distrito | Streaming, LOD, hitches | Hitch ≤ 16 ms |
| S-12 | Descarga/carga de recursos | Memoria, orden de liberación | Sin handles colgantes |
| S-13 | Esfera a 150 km/h contra pared de 5 cm | Tunneling con CCD | 100/100 sin atravesar (P1) |
| S-14 | 200 cuerpos sobre suelo, 600 pasos | Tiempo de simulación | p99 ≤ 4 ms en Release (P1) |
| S-15 | Recorrido de cámara de 30 min entre pilares | Penetración de cámara en obstáculos | Máximo 5 cm; medido 0,0000 m y 0 violaciones (P1) |

## 4. Criterios de Block 01

| # | Criterio | Umbral |
|---|---|---|
| 1 | 0–100 km/h | 8,5 s ± 0,5 |
| 2 | Frenada 50 km/h | 12 m ± 1 |
| 3 | Radio de giro estacionario | ± 5 % del modelo |
| 4 | Peatón evita coche | ≥ 95/100 semillas |
| 5 | Sin tunneling a 150 km/h | 100/100 |
| 6 | Cámara sin penetrar > 5 cm | 30 min de recorrido |
| 7 | Determinismo | Hash idéntico a 60 s |
| 8 | Simulación p99 | ≤ 4 ms |

Los umbrales 1–3 se calibran con EV-E-001/002/003 contra capturas del original legítimo; hasta entonces son objetivos de diseño, no de fidelidad.

### 4.1 Procedimiento de las métricas de vehículo (P2)

Escenario común a las tres métricas: suelo plano 500×500 m, vehículo colocado a la altura de apoyo (`r_rueda + recorrido_suspensión + media_altura`), 180 pasos de asentamiento con entrada nula, paso fijo de 1/60 s y bancada `liberty_sandbox --vehicle`.

| Métrica | Entrada | Medición | Objetivo |
|---|---|---|---|
| 0–100 km/h | Acelerador 1,0 desde reposo | Primer paso con `speed_kmh ≥ 100` | 8,5 s ± 0,5 |
| Frenada 50 km/h | Acelerar a fondo hasta 50 km/h, después freno 1,0 | Desplazamiento en Z hasta `speed_kmh ≤ 0,5` | 12 m ± 1 |
| Radio de giro | Volante 1,0; velocidad objetivo 0,5 m/s sostenida con acelerador proporcional | Arco recorrido por el eje trasero entre los pasos 240 y 420 dividido por el giro acumulado de rumbo | ± 5 % del modelo |

**Modelo de referencia del radio.** Bicicleta cinemático sobre el eje trasero: `R = batalla / tan(δ)`, con `batalla = 2,60 m` y `δ = 0,60 rad` → **3,80 m**. El ángulo `δ` es el comandado al eje (el que recibe el volante), no el de una rueda concreta: el controlador aplica Ackermann, de modo que la rueda interior gira más y la exterior menos, y la trayectoria del eje corresponde al ángulo medio geométrico.

Condiciones de validez de la medida: cuatro ruedas en contacto, sin deriva de chasis no nula (`v_lat ≈ ω·batalla/2`, giro sin deslizamiento), y velocidad estable durante la ventana de medida (variación < 10 %). Si el vehículo se vuelve inestable, la métrica se registra como `not_measured`; no se promedia una trayectoria que diverge.

## 5. Criterios por fase para el ragdoll

| Subfase | Criterio medible |
|---|---|
| Pasivo | El cuerpo colisiona y se asienta sin penetraciones > 2 cm |
| PD | Alcanza poses objetivo con error articular < 10° |
| Equilibrio | Permanece de pie ante empujón lateral de referencia en ≥ 70 % |
| Recuperación | Se levanta desde caída en ≥ 80 % de intentos |
| Protección | Ante impacto frontal simulado, reduce exponencialmente el riesgo de "golpe en cabeza" según configuración |

## 6. Captura de referencia del original

- Copia legítima, sin eludir protecciones.
- Captura a 60 fps con timestamps; medición por conteo de frames y referencias de calzada.
- Cada medición se registra en EVIDENCE.md con condiciones completas.
- Prohibido extraer o redistribuir recursos; el análisis es de comportamiento.

## 7. Gates de CI

1. Compilación limpia en Windows (MSVC) sin warnings nuevos.
2. Unitarias al 100 % en verde.
3. Escenarios de núcleo en verde.
4. Presupuestos de PERFORMANCE.md sin regresión > 10 %.
5. Determinismo: hash de referencia sin cambios no justificados.
6. Documentación actualizada en el mismo PR que el cambio.

## 8. Convenciones del arnés (P0 en adelante)

- **Nombres de test solo ASCII.** CTest pasa los filtros en la página de códigos ANSI de Windows, mientras Catch2 registra los nombres en UTF-8; un nombre con acentos o `ñ` nunca coincide y el test aparece como fallido aunque exista. Convención: `sistema: comportamiento en minusculas sin acentos`, p. ej. `reloj: respeta el maximo de pasos y descarta tiempo`.
- **Prefijo de sistema + tag:** cada caso lleva un prefijo (`reloj:`, `jobs:`, `arena:`, `pool:`, `eventos:`, `determinismo:`, `fisica:`, `jugador:`, `camara:`) y un tag Catch2 (`[time]`, `[jobs]`, `[memory]`, `[events]`, `[determinism]`, `[physics]`, `[player]`, `[camera]`).
- **Ejecución actual:** 32 tests registrados vía `catch_discover_tests`; se ejecutan con el preset de test de CMake o `ctest --test-dir out/build/windows -C Debug --output-on-failure`.
- **Física:** los tests que usan `PhysicsWorld` requieren `Joltd.dll`/`Jolt.dll` junto al ejecutable; CMake lo copia. Los nombres siguen siendo ASCII aunque el contenido hable de física.
- **Sin warnings nuevos:** el build usa `/W4 /permissive-`; un `[[nodiscard]]` descartado (C4834) cuenta como warning y se corrige en el mismo cambio.
- **Asignaciones:** `AllocationProbe` mide el delta del contador global. El sandbox headless falla con código 2 si el paso de simulación asigna memoria.
- **Cámara de 30 minutos:** `liberty_sandbox.exe --camera-stress` recorre 108.000 pasos con 12 pilares y devuelve código 3 si detecta penetraciones > 5 cm. El hash de posición permite comparar Debug, Release y repeticiones.

## 9. Captura de Tracy (P0)

1. Arrancar `liberty_sandbox.exe --window-seconds 6` con el cliente Tracy 0.15.0 compilado en el binario.
2. Antes de arrancar el sandbox, ejecutar el grabador oficial de la misma versión: `tracy-capture.exe -o capture.tracy -s 10 -f`.
3. Exportar con `tracy-csvexport.exe capture.tracy`; el CSV debe contener `JobSystem::parallel_for`, `EventBus::dispatch` y `frame update`.
4. Exportar frames con `tracy-csvexport.exe -F capture.tracy` y registrar p50/p95/p99 en PERFORMANCE.md.
5. La captura de P0 (2026-12-05) dio 5.079 frames y 10.514 zonas sobre build Debug, sin VSync; repetir en release antes de usar los tiempos para decisiones.
