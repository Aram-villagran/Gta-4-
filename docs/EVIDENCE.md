# EVIDENCE — Protocolo y registro de evidencias

## 1. Regla fundamental

Una hipótesis **nunca** se convierte en hecho por parecer razonable. Cada afirmación sobre GTA IV o sobre LIBERTY tiene nivel de confianza y, cuando aplica, una entrada en este registro.

## 2. Niveles de confianza

| Etiqueta | Significado |
|---|---|
| `[CONFIRMADO]` | Documentación oficial, declaración de desarrollador o fuente técnica fiable |
| `[OBSERVADO]` | Verificado por observación directa o reproducción experimental |
| `[INFERIDO]` | Explicación técnica probable sin verificación directa |
| `[PROPUESTO]` | Decisión de diseño de LIBERTY (no afirmación sobre el original) |
| `[DESCONOCIDO]` | No verificable con los medios disponibles |

## 3. Protocolo experimental (Módulo 03)

1. Formular hipótesis.
2. Definir situación reproducible.
3. Registrar condiciones iniciales (versión, plataforma, ajustes, estado del mundo, semilla).
4. Ejecutar y capturar (vídeo a tasa fija, telemetría si existe).
5. Medir variables con método explícito (p. ej. conteo de frames sobre captura a 60 fps).
6. Repetir ≥ 3 veces y comparar.
7. Identificar variables relevantes y explicaciones alternativas.
8. Asignar nivel de confianza.
9. Registrar próximo experimento.

Las capturas se obtienen **solo** de copias legítimas del juego, sin eludir protecciones. No se extraen ni redistribuyen recursos.

## 4. Esquema de entrada

```
ID:            EV-<tipo>-<nnn>   (tipo: D documental, O observación, E experimento, M medición)
Subsistema:
Hipótesis:
Condiciones:
Procedimiento:
Resultado:
Interpretación:
Alternativas:
Confianza:     CONFIRMADO | OBSERVADO | INFERIDO | DESCONOCIDO
Estado:        abierta | cerrada | refutada
Siguiente:
```

## 5. Registro documental

| ID | Subsistema | Afirmación | Confianza | Fuente |
|---|---|---|---|---|
| EV-D-001 | Motor | GTA IV usa RAGE | CONFIRMADO | Documentación pública, uso continuado de RAGE |
| EV-D-002 | Física | Rockstar licenció Bullet Physics | CONFIRMADO | Créditos del juego; ecosistema Bullet |
| EV-D-003 | Animación | GTA IV usa Euphoria/DMS de NaturalMotion | CONFIRMADO | Game Developer (Gamasutra), prensa 2006–2008 |
| EV-D-004 | Render | PC: DirectX 9.0c / SM3.0 | CONFIRMADO | Requisitos oficiales |
| EV-D-005 | Rendimiento | Port de PC CPU-bound | CONFIRMADO | Digital Foundry y análisis técnicos |
| EV-D-006 | Streaming | Modelos en `.img`, audio en `.rpf` | OBSERVADO | Herramientas comunitarias (OpenIV) |
| EV-D-007 | Scripting | VM propia con natives | OBSERVADO | ScriptHook, decompiladores comunitarios |
| EV-D-008 | Audio | Radio por streaming, buses, oclusión | INFERIDO | Comportamiento observable |
| EV-D-009 | Vehículos | Modelo de conducción propio sobre Bullet | INFERIDO (alta confianza) | Comportamiento no explicable por el controlador estándar de Bullet |

## 6. Experimentos planificados

| ID | Subsistema | Pregunta | Método | Fase |
|---|---|---|---|---|
| EV-E-001 | Vehículos | Aceleración 0–100 km/h por clase de vehículo | Captura a 60 fps, marcado de fotogramas | P2 |
| EV-E-002 | Vehículos | Distancia de frenada desde 50/100 km/h | Captura + referencias de calzada | P2 |
| EV-E-003 | Vehículos | Radio de giro estacionario y tendencia sub/sobreviraje | Circuito controlado | P2 |
| EV-E-004 | Peatones | Tiempo de reacción ante vehículo que embiste | Repetición con distancia inicial fija | P4 |
| EV-E-005 | Peatones | Comportamiento al presenciar delito vs. oírlo | Dos escenarios comparados | P4 |
| EV-E-006 | Tráfico | Distancia de seguridad y respuesta a semáforo | Observación en intersección fija | P3 |
| EV-E-007 | Policía | Secuencia detección → denuncia → llegada de unidad | Cronometraje desde el delito | P5 |
| EV-E-008 | Streaming | Tiempo hasta completar carga al cruzar distrito | Captura de pop-in y cronometraje | P6 |
| EV-E-009 | Ragdoll | Ángulos de recuperación y protección de cabeza | Análisis de clips de impacto | P4 |
| EV-E-010 | Física | Tunneling/penetración en impactos a alta velocidad | Escenarios repetidos | P1 |

## 7. Evidencias internas de LIBERTY

Los experimentos sobre nuestro propio sistema (EV-M-xxx) se registran igual, con la diferencia de que las condiciones incluyen build, commit y semilla. Un sistema no se declara terminado sin al menos una medición reproducible.

### EV-M-001 — Núcleo P0

```
ID:            EV-M-001
Subsistema:    Núcleo (bucle fijo, jobs, memoria, eventos, profiling)
Hipótesis:     El paso de simulación de P0 puede ser determinista y no asignar
               memoria, y la instrumentación Tracy registra jobs y frames.
Condiciones:   Windows 11, MSVC 14.44, Windows SDK 10.0.26100, build Debug,
               vcpkg (sdl3, catch2, tracy 0.15.0), 16 hilos lógicos.
Procedimiento: (1) 21 tests Catch2 vía CTest. (2) Sandbox --headless 10 dos
               veces, con AllocationProbe alrededor de los 600 pasos.
               (3) Captura tracy-capture -s 10 sobre ventana de 6 s y
               exportación con tracy-csvexport.
Resultado:     21/21 tests en verde. Headless idéntico en ambas ejecuciones:
               hash 366a03c93a4e02f2, sim_allocs=0, sim_frees=0.
               Captura: 5.079 frames, 10.514 zonas, p99 de frame 5,45 ms;
               JobSystem::parallel_for x360, EventBus::dispatch x5.077,
               frame update x5.077.
Interpretación: Los criterios de salida P0 quedan evidenciados en Debug.
Alternativas:  Diferencias de timing atribuibles a Debug, ausencia de VSync y
               arranque del proceso (frame máximo 252,8 ms).
Confianza:     OBSERVADO
Estado:        cerrada
Siguiente:     Repetir la captura en Release durante P1 y comparar p99.
```

### EV-M-002 — Física P1 (Jolt 5.7)

```
ID:            EV-M-002
Subsistema:    Física (mundo, colisiones, CCD, rendimiento)
Hipótesis:     Con CCD, una esfera a 150 km/h no atraviesa una pared de 5 cm;
               Jolt resuelve 200 cuerpos en menos de 4 ms p99 en Release.
Condiciones:   Windows 11, MSVC 14.44, build Debug y Release, Jolt 5.7
               (vcpkg), paso fijo 1/60, un solo hilo de física.
Procedimiento: Sandbox --physics: (A) 100 repeticiones de esfera r=0.2,
               41.6667 m/s contra muro de 0.05 m; (B) 200 cajas de 0.8 m
               soltadas sobre un suelo, 600 pasos cronometrados.
Resultado:     A: 100/100 sin cruzar el plano del muro.
               B Release: p99 0,344 ms, media 0,037 ms, max 0,405 ms.
               B Debug: p99 6,401 ms, media 0,744 ms, max 27,392 ms.
Interpretación: Los criterios de CCD y de presupuesto de simulación de P1
               se cumplen en Release con esta escena.
Alternativas:  El escenario deja dormir los cuerpos tras asentarse; una escena
               con 200 cuerpos activos de forma sostenida costará más.
Confianza:     OBSERVADO
Estado:        cerrada para estos escenarios
Siguiente:     Escena con jugador-cápsula y cámara; medir 30 min de recorrido.
```

### EV-M-003 — Jugador, cámara y escena P1

```
ID:            EV-M-003
Subsistema:    Juego (jugador-cápsula, cámara con colisión, escena visual)
Hipótesis:     El jugador-cápsula responde a entrada y salto; la cámara no
               penetra obstáculos más de 5 cm en 30 minutos; la escena física
               se ejecuta a paso fijo y compila con la instrumentación Tracy.
Condiciones:   Windows 11, MSVC 14.44, MSVC 19.44, build Debug y Release,
               Jolt 5.7, glm 1.0.3, SDL3, 32 tests Catch2, 60 Hz fijos.
Procedimiento: (1) CTest en Debug y Release. (2) --camera-stress dos veces en
               Debug y una en Release (108.000 pasos, 12 pilares, target en
               círculo, yaw y pitch variables); se mide con un segundo raycast
               la penetración entre objetivo y cámara. (3) --scene durante 3 s
               en Debug. (4) Captura Tracy 0.15.0 en Release sobre --scene 8 s.
Resultado:     32/32 tests en ambos perfiles.
               Cámara: max_penetration=0,0000 m, violations=0, distancia
               [0,947, 5,000] m, hash d80f2c6a36fa7c7a idéntico en las tres
               ejecuciones y en ambos perfiles.
               Escena: 13 cuerpos, 60 pasos fijos por segundo, 529–749 fps.
               Tracy Release: 5.160 frames, p99 de frame 4,626 ms, zona
               `scene step` media 1,97 µs, 5.158 apariciones.
Interpretación: Los criterios de salida de P1 quedan evidenciados en los
               escenarios enumerados; el gate de fase queda pendiente.
Alternativas:  El rayo de cámara no tiene grosor (no detecta geometría más fina
               que la línea de visión); la escena es cenital 2D y 13 cuerpos no
               representan la escala objetivo; los FPS carecen de VSync.
Confianza:     OBSERVADO
Estado:        cerrada para estos escenarios
Siguiente:     P2 (vehículos), iniciada tras el gate aprobado el 2026-12-05.
```

### EV-M-004 — Vehículo P2 (núcleo mecánico)

```
ID:            EV-M-004
Subsistema:    Vehículos (config, tren motriz, neumático, chasis raycast)
Hipótesis:     El vehículo de referencia alcanza 0-100 km/h en 8,5 s +-0,5,
               frena desde 50 km/h en 12 m +-1 y gira a volante a tope con un
               radio dentro del +-5 % del modelo bicicleta cinemático.
Condiciones:   Windows 11, MSVC 19.44, build Debug y Release, Jolt 5.7,
               glm 1.0.3, paso fijo 1/60 s, amortiguamiento del motor fisico a
               0, fuerzas de rueda aplicadas en el anclaje de la suspension.
Procedimiento: (1) CTest completo en Debug y Release (46 casos). (2) Banco
               --vehicle: asentamiento; acelerador a fondo hasta 100 km/h;
               freno a fondo desde 50 km/h; volante a tope a 0,5 m/s, medida
               del arco del eje trasero entre los pasos 240 y 420 dividido por
               el giro de rumbo acumulado. (3) Modelo de referencia del radio:
               R = 2,60 / tan(0,60) = 3,80 m, con direccion de Ackermann.
Resultado:     46/46 tests en ambos perfiles.
               Asentamiento: y = 0,973 m, 4 contactos, ralenti 850 rpm.
               0-100 km/h: 8,32 s (3.ª marcha, 4872 rpm).
               Frenada 50 km/h: 11,872 m en 1,617 s.
               Radio: 3,80 m medido frente a 3,80 m del modelo (+0,1 %),
               velocidad 0,58 m/s, deriva compatible con giro sin
               deslizamiento (v_lat = 0,20 m/s, omega = 0,152 rad/s).
               Cifras identicas en Debug y Release.
Interpretacion: Los tres objetivos de salida de P2.1-P2.3 quedan medidos. El
               error del radio sin Ackermann era +8 a +13 %; la causa era la
               deriva de signo opuesto entre rueda interior y exterior, no la
               rigidez del neumatico. Se mantiene el modelo cinemático como
               referencia porque el ensayo es estacionario y a baja velocidad,
               donde el deslizamiento de chasis es despreciable.
Alternativas:  La medida se hace solo a 0,5 m/s y volante a tope: no valida
               subviraje a velocidad de carretera. El vehiculo no tiene ABS,
               aerodinamica, diferencial ni transferencia de carga explicita
               (ver KNOWN_LIMITATIONS). Las cifras son objetivos de diseno de
               LIBERTY, no fidelidad al original.
Confianza:     OBSERVADO
Estado:        cerrada para estos escenarios
Siguiente:     P2.4 (dano, entrada/salida, camara); medicion Tracy del vehiculo.
```

## 8. Errores conocidos del registro

Ninguno todavía. Toda corrección se anota con fecha y motivo, sin borrar la entrada original.
