# SYSTEMS — Descomposición funcional

> Módulo 01 del brief. Estado: **diseñado en documento**, sin implementación. La columna «Estado» distingue lo especificado, lo parcialmente especificado y lo que sigue abierto.

## 1. Criterio

Cada subsistema se describe por: problema que resuelve, entradas, salidas, dependencias, consumidores, coste computacional y estrategia de reproducción. Un subsistema que no puede describirse así todavía no está entendido.

## 2. Catálogo

| # | Subsistema | Problema | Entradas | Salidas | Depende de | Consumido por | Coste | Estado |
|---|---|---|---|---|---|---|---|---|
| 1 | Núcleo de ejecución | Ordenar el tiempo y el trabajo | Reloj, entrada | Paso de simulación, snapshot | Plataforma | Todo | Bajo/medio | Especificado |
| 2 | Mundo y entidades | Representar objetos del mundo y su localización | Recursos, streaming | Registro de entidades, partición espacial | Núcleo, recursos | Simulación, render | Medio | Especificado |
| 3 | Recursos y streaming | Cargar/descargar contenido sin hitches | Posición y velocidad del jugador | Handles listos, entidades creadas | Núcleo, IO | Mundo, render, audio | Alto (I/O) | Especificado parcial |
| 4 | Física | Simular cuerpos, contactos y restricciones | Transformadas, impulsos | Nuevas transformadas, contactos, eventos | Mundo | Vehículos, personajes, objetos, cámara | Alto | Especificado |
| 5 | Vehículos | Conducir de forma creíble y configurable | Comandos, estado físico | Movimiento, daño, eventos | Física, mundo | Tráfico, jugador, audio, cámara | Alto | Especificado |
| 6 | Personajes y ragdoll activo | Cuerpo que reacciona y se recupera | Fuerzas, objetivos posturales | Pose, equilibrio, contactos | Física, animación | IA, reglas, audio | Muy alto | Especificado |
| 7 | Animación | Dar continuidad visual al movimiento | Estado físico, decisiones, clips | Pose de esqueleto, eventos de animación | Recursos, personajes | Render, audio | Medio/alto | Parcial |
| 8 | IA de peatones | Comportamiento autónomo creíble | Percepción, memoria, personalidad | Decisiones, órdenes de locomoción | Navegación, percepción | Tráfico, reglas | Alto | Especificado |
| 9 | Percepción | Que los NPC sepan solo lo que pueden percibir | Mundo, eventos | Estímulos con confianza | Mundo, física | IA, policía, testigos | Medio | Especificado |
| 10 | Navegación | Rutas coherentes por calle y acera | Grafo de vías, origen/destino | Ruta, waypoints | Mundo | Peatones, tráfico, policía | Medio | Parcial (P3.1–P3.2) |
| 11 | Tráfico | Sistema colectivo de vehículos | Grafo, semáforos, obstáculos | Movimiento de flota, eventos | Navegación, vehículos | Reglas, audio, cámara | Alto | Parcial (P3.3) |
| 12 | Combate | Resolver daño y reacciones | Entrada, estado de personajes | Impactos, daño, eventos | Física, animación, IA | Reglas, HUD | Medio | Parcial |
| 13 | Delitos y testigos | Convertir acciones en consecuencias | Eventos del mundo | Delito con testigos y ubicación | Percepción, eventos | Policía, HUD | Bajo/medio | Especificado |
| 14 | Policía y wanted level | Respuesta escalada y creíble | Delitos, percepción policial | Órdenes a unidades, estado de búsqueda | Navegación, IA, tráfico | HUD, audio | Medio/alto | Especificado |
| 15 | Misiones | Lógica de alto nivel desacoplada | Eventos, scripting | Objetivos, diálogos, cambios de mundo | Eventos, scripting | Mundo, HUD, audio | Medio | Especificado |
| 16 | Interacción | Jugador ↔ objetos/vehículos/puertas | Proximidad, entrada | Acciones y transiciones | Mundo, animación | Reglas, cámara | Medio | Especificado |
| 17 | Audio 3D | Sonido coherente con el mundo | Eventos, posición de cámara | Mezcla final | Recursos, mundo | Presentación | Medio | Especificado parcial |
| 18 | Render | Representar la ciudad | Snapshot del mundo, cámara | Imagen | Recursos, mundo | Presentación | Alto (GPU) | Especificado parcial |
| 19 | Interfaz | Mostrar estado y recibir órdenes | Estado de juego | HUD, menús | Reglas | Presentación | Bajo | Especificado |
| 20 | Persistencia | Guardar y restaurar progreso | Estado serializable | Ficheros versionados | Mundo, reglas | Carga de partida | Bajo | Parcial |

## 3. Detalle de los subsistemas críticos

### 5. Vehículos

- Modelo: cuerpo rígido único + 4 raycasts de rueda, suspensión muelle-amortiguador, Pacejka simplificada con círculo de fricción, tren motriz con curva de par, caja automática de 6 marchas con corte de par en el cambio y dirección delantera con Ackermann.
- Por qué raycast y no ruedas con constraint completo: coste estable con muchos vehículos y control directo de la fuerza normal; el constraint completo se reserva para casos especiales.
- Integración: fuerzas de rueda aplicadas en el anclaje de la suspensión; giro de rueda resuelto con un sistema lineal acoplado 2×2 (chasis-rueda) estable a 1/60 s; relajación lateral del neumático de 0,06 s.
- Rueda bloqueada: coeficiente de deslizamiento 0,85·μ mientras el freno supera el par que el neumático transmite; sin ABS ni reparto dinámico.
- Daño por zonas (`VehicleDamage`, ADR-0010): cinco estados en [0, 1] acumulados por la velocidad de cierre de cada contacto; el motor recorta el par, el frontal el ángulo de dirección, cada lado desvía la dirección y la adherencia de cada rueda cae con su eje y lado. Sin deformación visual.
- Transiciones (`VehicleInteraction`): entrar exige estar a menos de 2 m de la puerta (costado izquierdo) y saca la cápsula de la simulación; salir la recoloca sobre el suelo en la puerta con velocidad nula. Error de recolocación < 2 cm.
- Cámara de conducción (`ChaseCamera`): detrás del chasis a 6,5 m y 1,1 m de altura, guiñada hacia `rumbo + π` con retardo de 4 s⁻¹ y colisión por `FollowCamera` (raycast con margen de 0,3 m).
- Ver ADR-0012, ADR-0010, ADR-0002 y KNOWN_LIMITATIONS §2. Estado: núcleo mecánico, daño, transiciones y cámara implementados (P2.1–P2.4) e integrados en Block 01 (P2.5).

### Block 01 (P2.5)

- `Block01` es la escena de integración: calzada de 8 m a lo largo de +Z, aceras de 3,2 m y fachadas; coche aparcado, jugador junto a la puerta, un peatón que cruza y otro que camina por la acera. Un solo `update` por paso fijo: transición, control (coche o jugador), peatones, física y cámara.
- La cámara se elige por estado: `ChaseCamera` al conducir y `FollowCamera` a pie. La presentación solo lee `camera_pose()`, nunca la mueve.
- `PedestrianController` es **provisional**: ruta fija en ping-pong, velocidad constante y una única regla de cede (tiempo hasta el choque < 3 s con línea de visión, reanudación con 5 s). No es la IA de peatones de P4 ni comparte su percepción, memoria o utilidad; ver KNOWN_LIMITATIONS.
- Criterio de salida medido: 100/100 semillas sin atropello, 0–50 km/h en 3,92 s y error de salida de 0,004 m (TESTING §4.3, EV-M-006).

### 6. Personajes y ragdoll activo

- Fases: (a) ragdoll pasivo en Jolt; (b) controlador PD con objetivos de pose y límites articulares; (c) equilibrio sobre centro de masas y polígono de apoyo; (d) recuperación y protección de cabeza; (e) interacción con vehículos.
- No es Euphoria: es control procedimental propio. Las diferencias se documentan en KNOWN_LIMITATIONS.
- Criterio de avance por fase, no por sensación subjetiva: ver TESTING §4.

### 10. Navegación (P3.1)

- Representación: grafo 2D en el plano XZ con nodos (intersección o extremo de calle) y carriles rectos de nodo a nodo. Cada carril guarda inicio, fin, longitud, límite de velocidad, desplazamiento lateral y la lista de carriles alcanzables al final.
- Desplazamiento lateral: positivo a la **izquierda** del sentido de marcha A→B. Con conducción por la derecha, el carril de ida de cada brazo usa desplazamiento negativo, de modo que los dos sentidos quedan separados 3,5 m y cada uno a la derecha de su eje.
- Conexiones: solo se aceptan entre carriles contiguos (el final de uno es el origen del otro); cualquier otra devuelve falso y no modifica la red. Los giros y los carriles de giro llegan con la FSM de intersección (P3.4).
- Consultas: `point_at` acota `s` a la longitud, `point_at_offset` añade un desplazamiento lateral y `heading_at` devuelve el rumbo constante del carril (0 = +Z). Ninguna asigna memoria.
- Manzana de prueba: `make_cross(40)` — 5 nodos, 8 carriles y cuatro conexiones rectas. Es el escenario sobre el que se construyen P3.2–P3.5.
- Estado: implementada y probada (TESTING §4.4, EV-M-007). No hay todavía curvas, anchos por carril, jerarquía de vías ni rutas origen-destino.

### 10b. Seguimiento de carril (P3.2)

- `LaneFollower` convierte la pose del vehículo en mando de conducción: progreso y error lateral por proyección sobre el carril, punto de mira por delante (4 m + 0,8 s·v, acotado a 14 m), persecución pura con error de rumbo, dirección suavizada a 8 s⁻¹ y control de velocidad contra el límite del carril.
- Transición de carril: al superar el final se toma la primera continuación. En P3.2 todas las continuaciones son rectas; la elección de giro en una intersección es responsabilidad de la FSM de P3.4.
- Límite externo: `set_speed_limit_override` permite imponer el menor entre el límite del carril y otra restricción (lo usará el IDM de P3.3 para la distancia de seguridad).
- Sin memoria dinámica: el controlador no asigna y produce la misma salida para la misma secuencia de poses.
- Estado: implementado y probado (TESTING §4.5, EV-M-008): desviación máxima 0,00 m en recta, corrección de 1,20 m a 0,08 m y límite de velocidad respetado sin sobrepasar 7,98 m/s.

### 10c. IDM y flota de tráfico (P3.3)

- `IdmModel` es el modelo de seguimiento Intelligent Driver Model: la aceleración combina un término de carretera libre `A·(1 − (v/v₀)^δ)` con un término de interacción `−A·(s*/s)²`, donde `s* = s₀ + max(0, vT + v·Δv/(2√(ab)))`. Parámetros: `A = 1,5 m/s²`, `b = 2,0 m/s²`, `s₀ = 2,0 m`, `T = 1,4 s`, `δ = 4` y frenada máxima `8 m/s²`. Sin líder devuelve solo el término libre; con separación nula devuelve la frenada máxima.
- `TrafficFleet` mantiene el orden de actualización en tres fases: primero calcula el mando de todos los coches con el estado previo al paso, después actualiza todos los vehículos y por último avanza la física una sola vez. El resultado no depende del orden de iteración.
- Líder: el vehículo más cercano por delante a lo largo de la ruta, ya sea en el mismo carril o en sus continuaciones (hasta 8 saltos). La separación es la distancia de ruta menos 4 m (dos semilongitudes); su velocidad se proyecta sobre la dirección del carril del líder.
- Acoplamiento con el seguimiento de carril: la aceleración del IDM se integra un horizonte de 1 s y se recorta entre 0 y el límite del carril; ese valor entra como `speed_limit_override` en `LaneFollower`, de modo que la dirección sigue siendo responsabilidad del seguidor y el IDM solo modula la velocidad.
- Estado: implementado y probado (TESTING §4.6, EV-M-009). Veinte coches en recta convergen a una separación libre de 48,6 m con oscilación del 4,2 % y 13,41 m/s de media; veinte coches en el anillo circulan 10 minutos sin solaparse (separación mínima entre centros 14,35 m), a 7,60 m/s de media y con 924 cambios de carril resueltos. No hay semáforos, prioridades, adelantamientos ni coches de emergencia: eso llega en P3.4.

### 8–11. IA, percepción, navegación y tráfico

- Percepción: cono visual (≈110°, 40 m), línea de visión por raycast, audición por radio de evento con atenuación, memoria de 10–20 s por estímulo.
- Decisión de peatones: utilidad sobre objetivos + HTN para rutinas (caminar, esperar, cruzar, huir, llamar). FSM solo para locomoción.
- Tráfico: grafo de carriles + modelo de seguimiento IDM + FSM de intersección (aproximación, espera, cruce, salida).
- La policía comparte vehículo y navegación con el tráfico, con capa de comportamiento propia.

### 3. Streaming

- Celdas de 128 m; anillos activo/preload/inactivo; hysteresis 10 %; cancelación de cargas obsoletas.
- Presupuesto por frame; las cargas completadas se aplican al inicio del siguiente paso.
- Métricas: ms por frame, bytes cargados, pico de memoria, hitches.

### 17–18. Audio y render

- Audio: grafo de buses, voces con prioridad, espacialización, oclusión por raycast, Doppler.
- Render: pipeline moderno desacoplado de la estética original. La fidelidad buscada es funcional (materiales, clima, iluminación coherentes con la simulación).

## 4. Interacciones que el proyecto debe demostrar

Ciclo completo mínimo (Block 01 y siguientes):

1. Vehículo circula, frena y gira según su modelo.
2. Peatón percibe el vehículo, decide y evita.
3. Colisión genera evento; el evento alimenta audio y reglas.
4. Cámara sigue sin atravesar geometría.
5. Entrada/salida de vehículo mantiene coherencia de posiciones.

Cada una tiene escenario y umbral en [TESTING.md](TESTING.md).

Estado tras P2.5: la 1, la 2 (con la regla provisional de cede), la 4 y la 5 están demostradas en Block 01; la 3 se cumple a medias — el contacto real alimenta el daño por zonas, pero todavía no se publica como evento del bus para audio ni reglas.
