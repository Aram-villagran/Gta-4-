# ROADMAP — Fases y entregables

> Estimaciones para **una persona a tiempo completo**, sin producción de arte. Si es a tiempo parcial, multiplicar por 2–3. Cada fase termina con un gate de aprobación: no se inicia la siguiente sin criterios de salida cumplidos.

## 1. Regla de avance

Una fase no se cierra por fecha. Se cierra por **evidencia**:

- Entregables compilables y ejecutables.
- Tests y escenarios que pasan.
- Presupuestos de rendimiento respetados.
- Documentación actualizada.
- Gate de aprobación (cambio arquitectónico o de alcance).

## 2. Fases

### P0 — Núcleo (8–10 semanas)

> **Estado (2026-12-05):** criterios de salida cumplidos. Compilación limpia MSVC, 21/21 tests en verde, hash determinista, `sim_allocs=0` en 600 pasos y captura Tracy con jobs, eventos y frame marks verificada por export CSV. M0 alcanzado; el inicio de P1 queda a la aprobación del gate.

Módulos: 01–06 (parcial), 08 (memoria), 09 (eventos).

Entregable: ejecutable vacío con ventana, bucle fijo, job system, arenas y pools, bus de eventos, Tracy integrado, arnés de tests y CMake reproducible.

Salida:
- 0 clases de juego; solo servicios.
- Test de determinismo del bucle (misma secuencia de ticks).
- Tracy muestra jobs y frame time sin fugas.
- Sin asignaciones en el paso de simulación (verificado con contador).

### P1 — Mundo y física (10–14 semanas)

> **Estado (2026-12-05):** **gate aprobado; fase cerrada.** Base física sobre Jolt 5.7 con API propia; jugador-cápsula y cámara con colisión integrados; escena visual mínima `--scene`; CCD 100/100; estrés de 200 cuerpos con p99 0,344–0,618 ms en Release; recorrido de cámara de 30 minutos (108.000 pasos) con penetración máxima 0,0000 m y 0 violaciones; 32/32 tests en Debug y Release; captura Tracy Release de la escena.

Módulos: 12, 16–17 (render mínimo), 22, 23–24, parte de 27.

Entregable: escena de prueba con suelo, cajas y una pared; jugador-cápsula; cámara con colisión; raycasts; CCD probado.

Salida:
- Sin tunneling a 150 km/h contra pared de 5 cm en 100 repeticiones.
- Cámara sin penetración > 5 cm en recorrido de 30 min.
- Simulación p99 ≤ 4 ms con 200 cuerpos.
- Escenarios de física en TESTING pasan.

### P2 — Vehículos (12–16 semanas)

> **Estado (2026-12-05):** **gate aprobado; fase cerrada.** P2.1–P2.5 completadas. Métricas medidas: `0–100 = 8,32 s`, `frenada = 11,87 m`, `radio = +0,1 %` del modelo, transición con error < 2 cm, Block 01 con `0–50 = 3,92 s`, paso junto al peatón a 5,9 m de distancia y 100/100 semillas sin atropello; medición Tracy del vehículo hecha (19,2 µs por paso).

Módulos: 28–30, 33.

Entregable: vehículo configurable con tren motriz, suspensión, neumáticos, daño por zonas, entrada/salida del jugador y cámara de conducción.

Subfases:

1. **P2.1 — Núcleo mecánico:** `VehicleConfig`, curva de par, caja automática, Pacejka simplificada y tests unitarios. *(Completada 2026-12-05.)*
2. **P2.2 — Chasis raycast:** 4 ruedas con suspensión spring-damper, fuerzas de neumático y controlador sobre Jolt. *(Completada 2026-12-05.)*
3. **P2.3 — Métricas:** 0–100 km/h, frenada desde 50 km/h y radio de giro; banco de pruebas `--vehicle`. *(Completada 2026-12-05; medición Tracy del vehículo hecha en P2.5: 19,2 µs por paso.)*
4. **P2.4 — Daño y transiciones:** zonas de daño (ADR-0010), entrada/salida del jugador y cámara de conducción. *(Completada 2026-12-05.)*
5. **P2.5 — Integración Block 01:** calle, coche, peatón y cámara; M1. *(Completada 2026-12-05.)*

Salida:
- 0–100 en 8,5 s ±0,5 con parámetros de referencia.
- Frenada 50 km/h → 12 m ±1.
- Giro estacionario ±5 % del modelo teórico.
- Transición entrar/salir con error < 2 cm.
- Peatón que cruza y evita el coche en ≥ 95/100 semillas.
- **Milestone M1: Block 01 jugable.**

### P3 — Navegación y tráfico (8–10 semanas)

> **Estado (2026-12-05):** **en curso.** P3.1 (red viaria), P3.2 (seguimiento de carril) y P3.3 (IDM y flota) completadas; P3.4 en preparación. Gate de P2 aprobado el 2026-12-05.

Módulos: 15, 31–32, parte de 48.

Entregable: grafo de carreteras de una manzana de prueba, 20 vehículos IA con IDM y FSM de intersección, semáforos, vehículo de emergencia.

Subfases:

1. **P3.1 — Red viaria:** nodos, carriles rectos con desplazamiento lateral, longitud, límite de velocidad, conexiones entre carriles contiguos y consultas de geometría (`point_at`, `heading_at`); manzana de prueba en cruz. *(Completada 2026-12-05.)*
2. **P3.2 — Seguimiento de carril:** controlador que lleva el vehículo por un carril con dirección por error lateral y angular, y aceleración por distancia de seguridad. *(Completada 2026-12-05.)*
3. **P3.3 — IDM y flota:** modelo de seguimiento con separación estable, 20 vehículos en la manzana y ausencia de colisiones no resueltas en 10 minutos. *(Completada 2026-12-05.)*
4. **P3.4 — Intersecciones y semáforos:** FSM de aproximación, espera y cruce; semáforo respetado en ≥ 95 % de los cruces; vehículo de emergencia como caso prioritario. *(Código y tests en C++ desde `71b8e0c`; pendiente de gate.)*
5. **P3.5 — LOD de simulación y M2:** niveles de simulación por distancia sin discontinuidades visibles y tráfico colectivo cerrado en la manzana.

Salida:
- 20 vehículos sin colisiones no resueltas en 10 min.
- Distancia de seguridad estable (sin oscilación > 20 %).
- Semáforo respetado en ≥ 95 % de cruces medidos.
- LOD de simulación funcionando sin discontinuidades visibles.

### P4 — Personajes e IA (20–30 semanas) — fase más larga

Módulos: 25, 34–39, 38 (animación).

Entregable por subfases, cada una con gate:

1. Ragdoll pasivo.
2. Control PD con objetivos de pose.
3. Equilibrio y recuperación.
4. Percepción, memoria y utilidad para peatones.
5. Personalidad con efectos medibles.
6. Animación con blending e IK.

Salida:
- Recuperación de empujón en ≥ 80 % de intentos (criterio por fase).
- Peatón cruza avenida evitando tráfico en ≥ 95/100 semillas.
- Reacción diferente ante delito visto vs. oído (medible en tiempo y decisión).
- Sin transiciones visibles incoherentes en el ciclo caminar → caer → levantarse → caminar.

### P5 — Reglas de juego (12–16 semanas)

Módulos: 40–43, 10 (scripting).

Entregable: delitos, testigos, wanted level 0–6 con respuesta escalada, misión de prueba con objetivos y checkpoints.

Salida:
- Secuencia delito → testigo → denuncia → unidad llega en tiempo medible y coherente.
- La policía no aparece junto al jugador.
- Misión completable, fallable y reanudable desde checkpoint.
- Estado de misión serializable y restaurable.

### P6 — Mundo abierto (16–20 semanas)

Módulos: 11, 13–14, 18–21, 44–46.

Entregable: ciudad de prueba de 3–5 manzanas con streaming, interiores simples, clima, agua, audio completo, HUD y guardado.

Salida:
- Hitch máximo al cruzar celda ≤ 16 ms.
- Memoria ≤ 2 GB en escena activa.
- Clima afecta a superficies y conducción de forma medible.
- Guardado/carga íntegro con versión y checksum.

### P7 — Integración y rendimiento (continuo)

Módulos: 47–50.

Entregable: ecosistema integrado según Módulo 50, con métricas históricas y sin regresiones.

## 2.1 Implementación real por fase (2026-12-14)

Reparto según [ADR-0014](DECISIONS.md#adr-0014--relación-entre-el-núcleo-c-y-liberty_godot): el núcleo C++ es la referencia determinista y `liberty_godot/` el slice jugable.

| Fase | C++ (`engine/` + `game/`) | Godot (`liberty_godot/`) | Siguiente hito abierto |
|---|---|---|---|
| P0 | Bucle fijo, jobs, arenas, eventos y Tracy; hash determinista y `sim_allocs=0` [CONFIRMADO] | Bucle de Godot; sin equivalente propio | — |
| P1 | Física Jolt, CCD 100/100, cámara con colisión [CONFIRMADO] | Física de Godot y cámara jugable | Cámara volumétrica con *SphereCast* en Godot |
| P2 | Tren motriz, neumáticos, daño por zonas, Block 01 [CONFIRMADO] | Vehículo jugable, `vehicle_bench.gd` 22/22 [CONFIRMADO] | — |
| P3 | Red viaria, carril, IDM y flota; intersecciones y semáforos con código y tests (P3.4) [CONFIRMADO] | Tráfico civil con simulación por niveles (`AiScheduler`) y semáforos | Gate de P3.4; LOD de simulación (P3.5, ADR-0009) |
| P4 | Peatón provisional de Block 01 (ADR-0013) | Peatones con rasgos, reacciones y variedad (`slice11_variety_checks.gd` 978/978) [CONFIRMADO] | Cierre de PR #5 |
| P5 | — | Policía por estrellas y combate (`slice2_smoke.gd`) | Hallazgos restantes del Anexo B |
| P6 | — | Distrito procedimental, clima, día-noche y guardado (`slice2_smoke.gd`) | Hallazgos restantes del Anexo B |
| P7 | 85/85 tests en CTest; CI `cpp-build-test` | 1111/1111 en `slice2_smoke.gd`; CI `godot-smoke-and-lint` | Mantener CI en verde en cada PR |

## 3. Ruta crítica

```mermaid
graph LR
  P0 --> P1 --> P2
  P1 --> P3
  P2 --> P3
  P2 --> P4
  P3 --> P4 --> P5 --> P6
  P0 --> P7
```

- P2 y P3 pueden solaparse parcialmente (tráfico necesita vehículos, no al revés).
- P4 no empieza sin P2 y P3: la IA necesita mundo navegable y tráfico para validarse.
- P6 puede adelantarse en versión mínima (celdas + LOD) durante P3 para no llegar tarde al streaming.

## 4. Hitos demostrables

| Hito | Contenido | Fase |
|---|---|---|
| M0 | Bucle determinista + Tracy | P0 |
| M1 | Block 01: calle, coche, peatón, cámara | P2 |
| M2 | Tráfico colectivo en una manzana | P3 |
| M3 | Personaje que cae, se protege y se levanta | P4 |
| M4 | Delito → policía → persecución | P5 |
| M5 | Streaming de 3–5 manzanas sin hitches | P6 |

## 5. Deuda y guardarraíles

- Prohibido empezar P4 antes de que P2 y P3 tengan evidencia.
- Prohibido añadir módulos no planificados sin ADR y gate.
- Cada fase deja al menos un escenario nuevo en TESTING.md y una medición en PERFORMANCE.md.
- El mapa completo de Liberty City no es objetivo de ninguna fase.
