# RESEARCH — Contexto histórico y tecnológico

> Etiquetas: `[CONFIRMADO]` documentación o declaraciones fiables · `[OBSERVADO]` reproducido/verificado por observación · `[INFERIDO]` explicación técnica probable · `[PROPUESTO]` decisión del proyecto · `[DESCONOCIDO]` no verificable.

## 1. Objetivo

Fijar qué se sabe del funcionamiento de GTA IV, con qué nivel de confianza y qué permanece inaccesible, para que el diseño de LIBERTY se apoye en evidencia y no en mitología de foro.

## 2. Cronología

| Hito | Fecha | Estado |
|---|---|---|
| RAGE debuta en *Rockstar Table Tennis* | 2006 | [CONFIRMADO] |
| Rockstar licencia Euphoria (NaturalMotion) | 2006–2007 | [CONFIRMADO] por prensa contemporánea |
| GTA IV en Xbox 360 y PlayStation 3 | 29 abril 2008 | [CONFIRMADO] |
| GTA IV en PC (DirectX 9.0c) | 2–3 diciembre 2008 | [CONFIRMADO] |
| Episodes from Liberty City (TLaD / TBoGT) | 2009 | [CONFIRMADO] |

## 3. Plataformas y hardware

| Plataforma | CPU | GPU / memoria | Implicaciones |
|---|---|---|---|
| Xbox 360 | Xenon: 3 núcleos PowerPC in-order @3.2 GHz, 6 hilos HW, 1 MB L2 | Xenos, 10 MB eDRAM, 512 MB unificados | In-order + eDRAM favorecen pipelines predecibles y render diferido con MSAA barato; memoria unificada obliga a presupuestar streaming con dureza |
| PlayStation 3 | Cell: PPE + 7 SPE; RSX; 256 MB XDR + 256 MB GDDR3 | Split de memoria CPU/GPU | El SPU se usa para trabajos vectoriales (animación, física, culling); el split complica streaming y obliga a duplicar datos |
| PC 2008 | Doble/núcleo cuádruple, 2–3 GHz | 256–512 MB VRAM típicos (SM3.0) | Presupuesto de VRAM mínimo; el port queda CPU-bound y sensible a frecuencia de CPU |

[DINÁMICA DE 2008, INFERIDO]: con 512 MB unificados, un mundo abierto exige streaming agresivo, LOD por distancia y presupuestos de memoria por categoría. Las decisiones de LIBERTY (celdas, LOD, pools, handles) replican el **problema**, no la solución de Rockstar, que es desconocida.

## 4. Motor RAGE

- Motor interno de Rockstar, escrito en C++, multiplataforma, en uso continuo desde 2006. [CONFIRMADO]
- Responsabilidades plausibles: render, streaming, mundo, scripting, audio, integración de física y animación. [INFERIDO a partir del comportamiento y del uso posterior]
- Arquitectura interna (scheduler, ECS, formato de datos): **[DESCONOCIDO]**. Cualquier diagrama concreto de RAGE sería invención.

## 5. Física

- Rockstar licenció **Bullet Physics** para GTA IV; el crédito de Erwin Coumans aparece en el juego y la licencia está documentada en el ecosistema Bullet. [CONFIRMADO]
- Qué se construyó encima de Bullet (vehículos, personajes, constraints) es **[DESCONOCIDO]**. El comportamiento de conducción de GTA IV no es "el controlador de Bullet": es un modelo propio no documentado. [INFERIDO con alta confianza]
- LIBERTY usará Jolt como sustrato rígido y desarrollará encima su modelo de vehículo y su controlador de personaje (ver DECISIONS 0002, 0004).

## 6. Animación y Euphoria

- GTA IV usa Euphoria de NaturalMotion. [CONFIRMADO] Artículo contemporáneo de Gamasutra: paquete de animación procedural basado en DMS, que simula en CPU el control motor, músculos y biomecánica del personaje, generando adaptación en tiempo real.
- Euphoria **no es un ragdoll**: es un controlador de cuerpo completo que intenta alcanzar objetivos posturales bajo fuerzas externas. [CONFIRMADO por descripción del producto; [INFERIDO] en su implementación]
- Qué comportamientos concretos configuró Rockstar y con qué parámetros: **[DESCONOCIDO]**.
- LIBERTY no reproducirá Euphoria. Construirá un controlador PD sobre esqueleto con límites articulares, equilibrio y recuperación, y documentará las diferencias (ver KNOWN_LIMITATIONS).

## 7. Renderizado

- PC: DirectX 9.0c, Shader Model 3.0. [CONFIRMADO por requisitos oficiales]
- Iluminación diferida con sombras dinámicas, ciclo día/noche, clima, agua con reflexión/refracción aproximadas. [OBSERVADO en el juego; [INFERIDO] la técnica concreta]
- El port de PC es notoriamente CPU-bound, con cuellos de botella en simulación y draw submission más que en GPU. [CONFIRMADO por análisis técnicos públicos]
- LIBERTY no replica la estética original ni sus limitaciones de hardware: usará un pipeline moderno. Lo que se replica es la **coherencia funcional** (materiales, clima, iluminación acoplados a la simulación).

## 8. Streaming y formatos

- Modelos y mapas en archivos `.img`; audio en `.rpf`; ambos con índices internos. [OBSERVADO] documentado por herramientas comunitarias (OpenIV).
- Existencia de LODs por distancia, streaming de interiores y de audio de radio. [OBSERVADO]
- Política exacta de prioridades, presupuestos y hysteresis: **[DESCONOCIDO]**.
- LIBERTY define su propio formato y su propia política (ver ARCHITECTURE §8).

## 9. Scripting

- GTA IV ejecuta scripts compilados sobre una VM propia con tabla de funciones nativas; la comunidad documentó *natives* y decompiladores. [OBSERVADO por herramientas comunitarias; la VM interna es [DESCONOCIDO] en detalle]
- LIBERTY usará Lua 5.4 para lógica de misión y reglas, separada del núcleo (DECISIONS 0004).

## 10. Audio

- Motor de audio propio de RAGE con buses, oclusión, Doppler y radio por streaming. [INFERIDO por comportamiento; sin documentación oficial]
- LIBERTY implementará un grafo de audio propio con mezclador, buses, espacialización, oclusión y Doppler (Módulo 44).

## 11. Restricciones de 2008 y decisiones plausibles

[INFERIDO] Es razonable atribuir a las limitaciones de hardware: LOD agresivo, streaming por celdas, poblaciones con niveles de simulación, sombras de resolución moderada y uso intensivo de hilos de trabajo para física/animación. No hay evidencia pública de cómo se implementó cada técnica; se registran como hipótesis, no como hechos.

## 12. Incógnitas permanentes

- Modelo de vehículos y neumáticos.
- Scheduler y política de hilos.
- Heurísticas de streaming y presupuestos de memoria.
- Arquitectura de IA, percepción y memoria de NPC.
- Formato y semántica de datos internos de RAGE.
- Todo lo relativo al código fuente original.

Estas incógnitas **no bloquean** el proyecto: el objetivo es reproducir comportamiento observable, no clonar implementaciones.

## 13. Fuentes

- Game Developer / Gamasutra, *Grand Theft Auto IV Using NaturalMotion's Euphoria*.
- Digital Foundry, *Grand Theft Auto 4 PC: From Disaster Port To Path Traced Mod Showcase*.
- Wikipedia, *Euphoria (software)*; *Bullet (software)*.
- Grand Theft Wiki, *Bullet Physics Library*.
- OpenRW (rwengine/openrw): precedente de reimplementación desde cero y política de datos originales.
- Documentación comunitaria de formatos IMG/RPF (OpenIV) y de *natives* (ScriptHook), usada solo como evidencia de existencia y estructura, nunca para extraer recursos.
