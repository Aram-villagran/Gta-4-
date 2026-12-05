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

## Pendientes de decisión

| ID | Tema | Fase |
|---|---|---|
| ADR-0008 | Formato de serialización y versionado | P6 |
| ADR-0009 | Política de LOD de simulación (umbrales) | P3 |
| ADR-0010 | Modelo de daño de vehículos (zonas vs. deformación) | P2 |
| ADR-0011 | Backend de render definitivo (bgfx vs. Vulkan nativo) | P2 |
