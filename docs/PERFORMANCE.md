# PERFORMANCE — Presupuestos y metodología

> Estado actual (2026-12-05): **P1 medido en Debug y Release.** Existen capturas Tracy reales en ambos perfiles, el contador de asignaciones confirma cero reservas en el paso de simulación, y la escena física de P1 cumple CCD y presupuesto de simulación en Release. La escena visual es de depuración (13 cuerpos, vista cenital) y sus FPS no representan un juego completo.

## 1. Presupuestos por frame (60 Hz)

| Categoría | Presupuesto | Nota |
|---|---|---|
| Frame total p99 | ≤ 16,6 ms | A 60 Hz |
| Simulación CPU p99 | ≤ 8 ms | Block 01: ≤ 4 ms |
| Física | ≤ 3 ms | 200 cuerpos, 100 contactos activos |
| IA + tráfico | ≤ 2 ms | Con LOD escalonado |
| Animación | ≤ 1,5 ms | Blending + IK básico |
| Extracción de render | ≤ 1 ms | Sin asignaciones |
| Streaming | ≤ 1 ms de CPU por frame | I/O en otro hilo |
| Hitch al cargar celda | ≤ 16 ms | Medido como frame > 1,5× presupuesto |

## 2. Memoria

| Categoría | Presupuesto |
|---|---|
| RSS total escena activa | ≤ 2 GB |
| Mallas + texturas de celdas activas | ≤ 1 GB |
| Audio decodificado | ≤ 256 MB |
| Simulación (entidades, física) | ≤ 128 MB |

## 3. Escala objetivo

| Entidad | Cantidad a 60 fps |
|---|---|
| Vehículos simulados plenamente | 40 |
| Vehículos con LOD reducido | 60 |
| Peatones simulados plenamente | 80 |
| Peatones con LOD reducido | 220 |
| Objetos dinámicos | 100 |

## 4. Metodología

- **Tracy** para CPU, GPU y memoria; zonas nombradas por sistema.
- Medición sobre 5 minutos de escenario fijo, con semilla y cámara deterministas.
- Reportar p50, p95 y p99; la decisión se toma con p99.
- Comparación siempre contra el último resultado aceptado (benchmarks históricos).
- Mediciones en tres perfiles: mínimo (4 núcleos, iGPU), objetivo (8 núcleos, GPU media) y alto.

## 5. Reglas del camino caliente

- Cero asignaciones dinámicas en el paso de simulación (verificado por contador).
- Sin búsquedas en `std::map`/unordered en bucles por entidad; arrays compactos.
- Sin logs con formato en release salvo nivel error.
- Sin acceso al reloj de pared dentro de la simulación.

## 6. Registro de benchmarks

| Fecha | Build | Escenario | Frame p99 | Sim p99 | Memoria | Notas |
|---|---|---|---|---|---|---|
| 2026-12-05 | Debug, MSVC 14.44 | Sandbox ventana, 4.096 partículas por paso, 6,46 s | 5,45 ms | — (zona `frame update`: media 7 µs, máx. 0,91 ms) | — | Tracy 0.15.0: 5.079 frames, 10.514 zonas; sin VSync; no representativo de release |
| 2026-12-05 | Release, MSVC 14.44 | 200 cajas sobre suelo, 600 pasos, Jolt 5.7 | — | 0,344 ms (media 0,037; p50 0,002) | — | S-14; escena de caída con cuerpos durmiendo tras asentarse |
| 2026-12-05 | Debug, MSVC 14.44 | 200 cajas sobre suelo, 600 pasos, Jolt 5.7 | — | 6,401 ms (media 0,744) | — | S-14; aserciones activas y sin optimizar, no apto para presupuesto |
| 2026-12-05 | Release, MSVC 14.44 | 200 cajas sobre suelo, 600 pasos, Jolt 5.7 (repetición) | — | 0,618 ms (media 0,057; p50 0,001) | — | S-14; variación normal entre ejecuciones; sigue bajo el presupuesto de 4 ms |
| 2026-12-05 | Release, MSVC 14.44 | Escena visual P1: 13 cuerpos, 8 s, Tracy 0.15.0 | 4,626 ms (p99; media 1,671; máx. 441,9 ms por arranque) | `scene step` media 1,97 µs, máx. 0,254 ms | — | 5.160 frames; sin VSync; zona única `scene step`; FPS 529–749 |

**S-15 (cámara, 30 min):** 108.000 pasos de actualización y raycast; penetración máxima 0,0000 m, 0 violaciones > 5 cm. No es una métrica de frame; valida el criterio de seguridad de cámara de TESTING §4.

**P2 (vehículo):** los cuatro casos `[vehicle]` tardan 0,25–0,50 s por caso en CTest (Release y Debug respectivamente, 0,38–0,50 s en Debug). Ese tiempo incluye la inicialización de Jolt y del mundo, así que **no** es un costo por paso. El controlador añade 4 raycasts y 4 evaluaciones de neumático por paso; el costo debe medirse con Tracy antes de usarlo para decisiones (ver KNOWN_LIMITATIONS).

## 7. Procedimiento ante regresión

1. Reproducir con la misma semilla y perfil.
2. Localizar la fase con Tracy; no adivinar.
3. Comparar con el commit anterior (bisect si es necesario).
4. Corregir la causa, no el síntoma.
5. Registrar la medición posterior y la decisión.
