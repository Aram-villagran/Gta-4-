# DECISIONS — Registro de decisiones de arquitectura (ADR)

Formato: contexto → decisión → consecuencias → alternativas descartadas. Una decisión no se cambia sin un ADR nuevo que la supersede.

---

## ADR-0001 — Stack: C++20 con motor propio

**Contexto:** el objetivo es comprender y controlar la simulación de un mundo abierto, no entregar un juego comercial.

**Decisión:** motor propio en C++20 sobre librerías seleccionadas: SDL3 (plataforma), bgfx o SDL_GPU tras abstracción (render), Jolt (física), EnTT (ECS), glm (matemáticas), Lua 5.4 + sol2 (scripting), ImGui + Tracy (herramientas), Catch2 (tests), CMake + vcpkg (build).

**Consecuencias:**
- Control total del frame, la memoria y la simulación.
- Coste inicial alto: herramientas y editor son trabajo propio.
- Portabilidad inicial limitada a Windows; el diseño evita dependencias de plataforma.

> **Actualización (2026-12-14):** este ADR rige el núcleo C++ (`engine/` + `game/`). La relación con el slice jugable en Godot (`liberty_godot/`) la fija [ADR-0014](#adr-0014--relación-entre-el-núcleo-c-y-liberty_godot).

**Alternativas descartadas:** Godot 4 (rápido de arrancar, pero oculta y limita los sistemas objeto de estudio), Unity DOTS (ECS potente pero física cerrada y dependencia del editor), Unreal 5 (render excesivo para el objetivo y física no sustituible sin pelear con Chaos).

---

## ADR-0002 — Física: Jolt como sustrato, modelos propios encima

**Contexto:** Bullet es lo que usó Rockstar [CONFIRMADO], pero su modelo de vehículos y personajes no está documentado. Reproducir el comportamiento exige modelos propios.

**Decisión:** Jolt para cuerpos rígidos, contactos, CCD y queries. Vehículos y personajes se construyen como capas propias (raycast vehicle, PD controller), sin usar los controladores de ejemplo como solución final.

**Consecuencias:**
- Base rápida y mantenida; el trabajo interesante queda en nuestro código.
- Hay que validar que Jolt cubre los casos (masas extremas, muchos contactos, estabilidad de restricciones).

**Alternativas descartadas:** Bullet (más lento y menos mantenido en 2026), PhysX (licencia y caja negra), Chaos (atado a Unreal).

---

## ADR-0003 — ECS con EnTT, servicios fuera del ECS

**Contexto:** cientos de entidades heterogéneas, necesidad de añadir tipos sin tocar el núcleo, iteración determinista donde haga falta.

**Decisión:** EnTT como base ECS. Servicios con ciclo de vida propio (renderer, mixer, streaming) quedan fuera del ECS como interfaces.

**Consecuencias:**
- Composición flexible; sin jerarquías profundas.
- La iteración no es determinista por defecto: los sistemas que lo requieran ordenan por id o mantienen almacenamiento propio.

**Alternativas descartadas:** herencia OOP (frágil a escala), ECS propio desde cero (coste alto sin beneficio inicial), actores con mailboxes (más coste de comunicación).

---

## ADR-0004 — Scripting: Lua para misión y reglas

**Contexto:** misiones y reglas deben cambiar sin recompilar y sin acoplarse al motor. Escribir una VM propia es un proyecto aparte que no aporta al objetivo.

**Decisión:** Lua 5.4 integrado con sol2, exponiendo una API de misión estable sobre eventos y entidades. El núcleo (física, vehículos, IA) permanece en C++.

**Consecuencias:**
- Iteración rápida de contenido; riesgo de lógica pesada en scripts (se limita por API).
- La API es un contrato versionado.

**Alternativas descartadas:** VM de bytecode propia (coste/beneficio desfavorable), C++ compilado para misiones (ciclo lento), behavior trees como único mecanismo (insuficiente para misiones con estado).

---

## ADR-0005 — Alcance: vertical slice medible, no recreación

**Contexto:** reconstruir GTA IV completo no es viable para un individuo; el valor está en la arquitectura y en la evidencia.

**Decisión:** el objetivo es un vertical slice de escala manzana (Block 01) y su ampliación progresiva a un entorno urbano pequeño, con métricas de fidelidad frente a comportamientos observados.

**Consecuencias:**
- Se rechazan explícitamente mapa completo, historia, misiones originales y contenido con copyright.
- Todo lo que no esté en el slice queda documentado como fuera de alcance.

---

## ADR-0006 — Determinismo: intra-binario, no cross-platform

**Contexto:** el determinismo exacto entre plataformas y compiladores es caro y no aporta al objetivo.

**Decisión:** la simulación es determinista para un mismo binario, misma build y misma secuencia de entradas. Se prohíbe leer reloj de pared, usar RNG no sembrado o iterar contenedores no ordenados en sistemas críticos.

**Consecuencias:**
- Reproducibilidad suficiente para tests y depuración.
- No se promete determinismo entre máquinas distintas.

---

## ADR-0007 — Recursos: solo propios o CC0

**Contexto:** el proyecto no puede usar ni redistribuir arte de Rockstar.

**Decisión:** assets propios o con licencia compatible (Kenney, Quaternius, Poly Haven, ambientCG), registrados en `assets/LICENSES.md`. Pipeline glTF con validación de escala y orientación.

**Consecuencias:**
- La ciudad tendrá estética propia.
- Se necesita un pipeline de importación y validación desde P1.

---

## ADR-0012 — Dinámica del vehículo: integración estable y geometría real

**Contexto:** el chasis raycast con neumáticos de rigidez lateral alta es rígido para el paso explícito de 1/60 s. Los primeros intentos alternaban tracción y deslizamiento en pasos consecutivos (chattering a Nyquist), perdían agarre medio y hacían que el radio de giro superase el modelo entre un 8 y un 13 %. Además, Jolt añadía amortiguamiento oculto que falseaba la aceleración.

**Decisión:**
- Fijar `mLinearDamping` y `mAngularDamping` a 0 y modelar las pérdidas explícitamente.
- Aplicar las fuerzas de rueda en el anclaje de la suspensión, no en la huella: es donde la suspensión transmite la reacción al chasis.
- Integrar el giro de cada rueda con el sistema lineal acoplado 2×2 (velocidad del chasis, velocidad angular de rueda) en lugar de integración explícita, conservando la inercia real de rueda.
- Filtrar la velocidad lateral con la longitud de relajación (τ = 0,06 s) antes de calcular el ángulo de deriva.
- Añadir Ackermann a la dirección delantera, derivando los ángulos interior y exterior del radio comandado.
- Modelar la rueda bloqueada con un coeficiente de deslizamiento del 0,85 de μ en vez de evaluar la fórmula mágica en deslizamiento −1.

**Consecuencias:**
- Las tres métricas de P2 quedan dentro de sus ventanas y las cifras son idénticas en Debug y Release.
- El modelo gana estados explícitos (relajación, bloqueo, Ackermann) que hay que documentar y probar; no hay ABS, EBD ni diferencial.
- El τ de relajación es un parámetro numérico-físico: si se cambia el paso fijo, debe recalibrarse.

---

## ADR-0010 — Daño de vehículos: zonas acumuladas, no deformación

**Contexto:** el daño visible del original es deformación de malla con pérdida de geometría. Reproducirlo exige malla deformable, materiales y un coste de física y render que no cambian el comportamiento medible del coche, que es lo que este proyecto estudia. P2 necesita, además, una señal de daño que alimente reglas, audio y HUD sin acoplar el vehículo a la presentación.

**Decisión:**
- El daño es un estado por zonas (frontal, trasera, izquierda, derecha y motor), cinco flotantes en [0, 1] acumulados por impacto.
- El impacto se puntúa por la velocidad de cierre normal: sin daño por debajo de 2 m/s y 0,5 por zona y golpe a 22 m/s; los golpes se suman y saturan en 1.
- El punto de contacto se traduce al marco local del chasis con la transformada que trae el aviso de contactos (el mundo está bloqueado durante el callback) y se asigna a la zona por su posición: morro central → motor, morro lateral → frontal, cola → trasera, costados → lateral.
- Los efectos son lineales y monótonos: el motor pierde hasta el 75 % del par, el frontal hasta el 60 % del ángulo de dirección, cada lado desvía la dirección 0,10 rad × (daño_derecha − daño_izquierda), y la adherencia de cada rueda cae con su eje y su lado, con suelo del 30 %.
- Sin reparación y sin deformación visual: la presentación puede leer `damage()` y decidir.

**Consecuencias:**
- El coste por paso es despreciable y determinista; el daño es serializable con cinco flotantes.
- No hay abolladuras, cristales ni pérdida de piezas: KNOWN_LIMITATIONS lo declara.
- Las constantes de efecto son objetivos de diseño hasta validarlos contra el original (EVIDENCE EV-E-004 pendiente), no hechos del original.

---

## ADR-0013 — Peatón de Block 01: regla de cede provisional, no IA de P4

**Contexto:** el criterio de M1 exige un peatón que cruce la calle y evite el coche, pero la IA de peatones (percepción con cono visual, memoria, utilidad, HTN y animación) está planificada para P4 y depende de subsistemas que aún no existen. Posponer el peatón a P4 dejaría Block 01 sin el ciclo completo que M1 pide demostrar.

**Decisión:**
- Se implementa `PedestrianController` como módulo provisional: ruta fija en ping-pong a velocidad constante, cápsula vertical movida por velocidad y una única regla de cede.
- La amenaza se define con tres condiciones simultáneas: distancia ≤ 26 m, velocidad de cierre ≥ 0,5 m/s y tiempo hasta el choque estimado sobre la distancia recta < 3 s, con línea de visión libre por raycast al vehículo.
- Al ceder, el peatón retrocede en línea recta al extremo seguro más cercano de su ruta y espera; reanuda cuando la amenaza desaparece con 5 s de holgura (histéresis 3 s/5 s).
- El módulo no comparte código con la IA futura: cuando P4 llegue, `PedestrianController` se sustituye por el controlador de percepción/utilidad y este queda como referencia de comportamiento en tests.


**Consecuencias:**
- Block 01 demuestra el ciclo coche → peatón → cruce sin adelantar la fase de IA.
- La regla es honesta y medible: 100/100 semillas entre 15 y 70 km/h, distancia mínima 2,09 m.
- El peatón no percibe, no recuerda, no planifica, no reacciona a impactos ni se anima: KNOWN_LIMITATIONS lo declara y TESTING §4.3 no lo confunde con el criterio de P4 ("peatón cruza avenida evitando tráfico en ≥ 95/100 semillas"), que se evaluará con la IA real.

---

## ADR-0014 — Relación entre el núcleo C++ y `liberty_godot`

**Contexto:** ADR-0001 descartó Godot 4 como motor, pero el repositorio contiene hoy dos bases de código activas: el núcleo C++20 (`engine/` + `game/`, 85/85 tests en CTest) y `liberty_godot/` (Godot 4.7.1, 1111/1111 comprobaciones en `slice2_smoke.gd`, 22/22 en `vehicle_bench.gd`). [CONFIRMADO] Sin una regla explícita, cada sistema nuevo podría duplicarse en ambas o migrar entre ellas sin criterio.

**Decisión:**
- `liberty_godot/` es el **vertical slice jugable y banco de sistemas de juego**: render, streaming urbano, IA de peatones, tráfico, vehículo jugable, clima y combate.
- El núcleo C++ (`engine/` + `game/`) es el **motor determinista de referencia y simulación aislada**: bucle fijo con hash determinista, `sim_allocs=0` en el paso de simulación, física sobre Jolt y solvers puros sin dependencia de render.
- **Regla de convergencia:** no se porta ningún sistema a GDExtension por especulación. La frontera C++ ↔ Godot solo se cruza cuando un benchmark medido (`perf_bench.gd`, `vehicle_bench.gd` o equivalente) demuestra un cuello de botella real en GDScript; el ADR que autorice el cruce debe citar la medición antes y después.
- Un sistema tiene **un solo dueño** (ver tabla en README). Si existe en ambos lados, el lado no dueño se declara referencia y no recibe funcionalidad nueva.

**Consecuencias:**
- ADR-0001 sigue vigente para el núcleo C++; deja de describir la totalidad del proyecto.
- El gameplay itera en Godot sin esperar al motor propio; el núcleo C++ conserva sus garantías medibles (determinismo, cero asignaciones).
- La CI valida ambos lados por separado (`.github/workflows/ci.yml`).
- Riesgo aceptado: divergencia de comportamiento entre implementaciones duplicadas; se mitiga con la regla de un solo dueño.

**Alternativas descartadas:** migrar todo a Godot (se pierden determinismo y control de memoria verificados en P0–P2), migrar todo a C++ (detiene el slice jugable, que ya cubre sistemas de P4–P6), portar a GDExtension por adelantado (coste sin evidencia de necesidad).

---

## Pendientes de decisión

| ID | Tema | Fase |
|---|---|---|
| ADR-0008 | Formato de serialización y versionado | P6 |
| ADR-0009 | Política de LOD de simulación (umbrales) | P3 |
| ADR-0011 | Backend de render definitivo (bgfx vs. Vulkan nativo) | P2 |
