# KNOWN LIMITATIONS — Límites declarados

Este documento existe para impedir que el proyecto se engañe a sí mismo. Todo límite aquí es deliberado o inevitable, no un fallo oculto.

## 1. Sobre el original

- No hay acceso al código fuente de GTA IV ni se intentará obtenerlo. Todo lo que se afirme del original tendrá nivel de confianza y fuente en EVIDENCE.md.
- La implementación interna de RAGE, el modelo de vehículos, el scheduler, las heurísticas de streaming y la IA son **[DESCONOCIDO]**. No se presentarán diagramas de ellos como si fueran hechos.
- No se extraen ni redistribuyen recursos, audio, texto ni datos del juego.

## 2. Sobre LIBERTY

- **No es GTA IV ni una recreación.** Es una arquitectura funcional propia inspirada en sus comportamientos observables.
- **No habrá mapa completo de Liberty City**, ni historia, ni misiones originales, ni personajes, ni emisoras.
- **Euphoria no se reproduce.** Se implementa un controlador de personaje físicamente simulado (PD + equilibrio) y se documentan las diferencias: no hay síntesis de movimiento aprendida ni el mismo grado de adaptación conductual.
- **El modelo de vehículos es aproximado.** Pacejka simplificada + raycast; no reproduce exactamente las sensaciones del original, solo sus tendencias medibles.
- **Determinismo solo intra-binario** (ADR-0006). No se promete entre plataformas.
- **Sin multijugador**, sin red, sin editor de niveles completo (habrá herramientas de depuración).
- **Escala limitada** a los objetivos de PERFORMANCE.md; no se simulará la ciudad entera con población plena.
- **Estética propia**: assets CC0 o propios; el aspecto no será el de Liberty City.
- **Plataforma inicial**: Windows. El diseño es portable, pero otros sistemas no se validan hasta que exista una fase dedicada.

### Límites de P1 (2026-12-05)

- **Física monohilo**: `PhysicsWorld` usa `JobSystemSingleThreaded` de Jolt. Se prioriza el determinismo y la depuración; el paralelismo de física queda para una fase posterior con medición propia.
- **Jugador-cápsula mínimo**: movimiento en ejes del mundo, sin rampas ni escalones, sin animación ni control relativo a cámara. La rotación está bloqueada; no hay estados de caída o agachado.
- **Cámara por rayo**: la colisión usa un rayo sin grosor desde el objetivo. Garantiza que la línea de visión no cruza geometría, no que todo el volumen de la cámara quede libre; geometría más fina que el rayo puede pasar desapercibida.
- **Escena visual de depuración**: proyección cenital 2D con SDL3, no un renderer 3D. Sus FPS (13 cuerpos, sin VSync) no son un presupuesto de frame del juego final.
- **Carga y estrés acotados**: S-14 duerme los cuerpos tras asentarse; S-15 usa un objetivo analítico. No sustituyen una escena de juego con jugador, tráfico e IA simultáneos.

### Límites de P2.1–P2.3 (2026-12-05)

- **Sin ABS ni EBD.** El freno reparte par fijo 62/38 entre ejes y bloquea la rueda cuando el par supera lo que el neumático puede transmitir. Una frenada real con ABS modula la presión; aquí no.
- **Modelo de rueda bloqueada fijo.** Se usa `0,85·μ·Fz` como fricción de deslizamiento, independiente de la velocidad y de la temperatura. No hay curva de deslizamiento pura ni recuperación de agarre.
- **Control de tracción artificial.** El par por rueda motriz se limita al 85 % del agarre disponible para evitar que el sistema explícito diverja al patinar; no es un controlador de tracción real.
- **Sin diferencial.** Ambas ruedas motrices reciben el mismo par; no hay reparto por velocidad ni bloqueo.
- **Ackermann ideal.** Los ángulos interior/exterior se derivan del radio geométrico; no hay flexibilidad de dirección, ni ángulo de avance, ni autocentrado.
- **Relajación lateral como estabilizador numérico.** τ = 0,06 s a 60 Hz. Es a la vez una aproximación física (longitud de relajación) y una condición de estabilidad; a otro paso fijo hay que recalibrarla.
- **Sin aerodinámica, sin resistencia al aire y sin freno motor.** La desaceleración en recta depende solo de rodadura y frenos.
- **Transferencia de carga solo por suspensión.** No hay barra estabilizadora ni reparto explícito de masas suspendidas/no suspendidas; las cargas por rueda salen del muelle-amortiguador y del balanceo.
- **Radio medido solo a 0,5 m/s y volante a tope.** No valida subviraje a velocidad de carretera ni estabilidad transitoria; el ensayo es estacionario.
- **Sin medición Tracy del vehículo.** El costo por paso del controlador (4 raycasts + 4 evaluaciones de neumático) no está medido todavía contra el presupuesto de física de ≤ 3 ms.

## 3. Lo que este proyecto no pretende

- Competir con un estudio.
- Demostrar cómo está hecho GTA IV internamente.
- Producir contenido jugable comercializable basado en la propiedad intelectual de Rockstar.

## 4. Revisión

Este documento se actualiza al cerrar cada fase. Un límite que desaparezca se elimina con fecha y justificación; nunca se borra en silencio.
