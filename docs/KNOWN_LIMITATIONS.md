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

### Límites de P2.4 (2026-12-05)

- **Daño sin deformación.** Cinco flotantes por vehículo; no hay abolladuras, cristales rotos, piezas sueltas ni pérdida de geometría. La presentación puede leer `damage()`, pero la malla no cambia.
- **Daño acumulativo sin reparación.** No hay taller, ni `clear()` en juego, ni desgaste por uso: solo impactos.
- **Zonas por caja local.** El punto de contacto se clasifica con umbrales fijos sobre el marco del chasis; un golpe en un vértice ambiguo puede caer en una zona vecina. No hay zonas de cristales ni de ocupantes.
- **Un impacto por contacto nuevo.** Jolt avisa del primer punto del manifold (`OnContactAdded`); un golpe que genere varios puntos o contactos sucesivos aporta varios golpes pequeños, no un único pico.
- **Efectos lineales.** Par, ángulo y adherencia degradan proporcionalmente al daño; no hay umbrales de fallo mecánico (motor que se cala, dirección que se bloquea) ni probabilidad de avería.
- **Entrada/salida instantáneas.** No hay animación ni duración: la cápsula desaparece y la transformación ocurre en un paso. La puerta está siempre en el costado izquierdo.
- **Salida sin comprobación de hueco.** Si hay un obstáculo en la puerta, la cápsula se coloca dentro; Jolt la resuelve en los pasos siguientes con penetración inicial.
- **Cámara de conducción rígida.** Sin control manual, sin zoom, sin cabeceo dinámico ni oscilación por aceleración; la guiñada solo sigue el rumbo con un retardo fijo de 4 s⁻¹.

### Límites de P2.5 (2026-12-05)

- **Peatón provisional.** `PedestrianController` no es la IA de P4: ruta fija en ping-pong, una sola velocidad, sin percepción (solo mide distancia, cierre y línea de visión a *un* vehículo), sin memoria, sin utilidad ni estados de espera/cruce/huida. No hay esqueleto, animación ni reacción al impacto.
- **Una regla de cede, no un planificador.** Retrocede en línea recta al extremo seguro más cercano de su ruta; no elige itinerario, no mide huecos ni asiente con la cabeza al conductor. La histéresis de 3 s/5 s es un par de umbrales fijos.
- **El peatón no es una amenaza para el coche.** Aunque lo atropelle, la cápsula de 80 kg apenas altera el chasis; no hay eventos de atropello, ni consecuencias, ni registro.
- **Manzana de una sola calle.** 8 m de calzada, dos aceras y dos fachadas rectangulares; sin cruces, semáforos, mobiliario, aparcamiento ni tráfico. El tráfico y la red de calles llegan en P3.
- **Cámara sin control.** Cambia sola entre persecución y seguimiento; la guiñada a pie sigue la dirección de movimiento (`atan2`) con suavizado de 6 s⁻¹ dependiente del paso. No hay ratón, ni órbita, ni zoom.
- **Vista 2D de depuración.** `--block01` dibuja la manzana en cenital con SDL3: no hay malla 3D, iluminación, materiales ni animación. El desplazamiento de la ventana cambia lo que se ve, no lo que se simula.
- **Sin registro de eventos de la manzana.** Entrar, salir, ceder el paso o chocar no publican eventos en el bus de P0; la presentación lee estado, no eventos de juego. Las reglas de delito y testigos llegan en P5.
- **Sin LOD de simulación.** El vehículo se actualiza cada paso aunque esté aparcado: 19,2 µs de media por paso en Release (PERFORMANCE). Con veinte vehículos IA serían ~0,38 ms por paso; el LOD de simulación es una decisión pendiente (ADR-0009, P3).

### Límites de P3.1–P3.2 (2026-12-05)

- **Red de carriles rectos.** Los carriles van de nodo a nodo sin curvas ni arcos: un giro cambia el rumbo de golpe en el nodo y el vehículo lo afronta a velocidad de carril. No hay carriles de giro, anchos variables, jerarquía de vías ni aceras en el grafo.
- **Una intersección es un punto.** Todos los carriles de un cruce comparten nodo; no hay caja de intersección, prioridad, ni control de ocupación hasta P3.4.
- **Continuación única.** `LaneFollower` toma la primera continuación del carril; no elige el giro según el destino ni respeta la preferencia de paso. No hay rutas origen-destino.
- **Seguimiento sin feedback lateral explícito.** El control es persecución pura sobre el punto de mira: no corrige por error lateral directo ni anticipa curvatura (no hay curvatura que anticipar en un carril recto). El controlador tampoco gobierna el freno por obstáculo: la distancia de seguridad llega con el IDM de P3.3.
- **Límite de velocidad uniforme por carril.** Un único límite por carril, sin señales, sin cambios por clima ni por proximidad a una intersección.
- ~~**Sin tráfico todavía.**~~ `LaneFollower` se prueba con un vehículo aislado; no hay flota, ni interacción entre vehículos, ni oclusión entre ellos. *(Superado en P3.3: `TrafficFleet` añade la flota y su interacción; ver EV-M-009.)*

### Límites de P3.3 (2026-12-05)

- **Una sola calibración de conductor.** Todos los vehículos comparten los mismos parámetros del IDM (A 1,5; b 2,0; s₀ 2,0 m; T 1,4 s; δ 4). No hay conductores agresivos, lentos ni distraídos, ni dispersión estadística entre coches.
- **Sin cambio de carril voluntario.** El único cambio de carril es el de continuación al final del carril actual (el primero de `next`); no hay adelantamiento, ni elección de carril por destino, ni maniobra de incorporación.
- **Líder por ruta, no por espacio.** `route_gap` recorre el mismo carril o hasta 8 continuaciones para cada pareja, así que cada paso cuesta O(N²) en coches. Con 20 coches es despreciable (≈0,1 ms por paso en Release), pero no es la estructura que se usará con la ciudad entera: la partición espacial y el LOD de P3.5 lo sustituyen.
- **El IDM solo modula la velocidad.** La dirección sigue siendo persecución pura sin anticipación de giro; la aceleración del IDM se integra con un horizonte fijo de 1 s y se recorta entre 0 y el límite del carril. Es un acoplamiento, no el IDM canónico que actúa directamente sobre el acelerador.
- **Sin semáforos ni prioridad.** Una intersección sigue siendo un punto: los coches se cruzan guiados solo por el IDM y por la suerte de no compartir trayectoria exacta. Los escenarios medidos no tienen cruces reales (recta y anillo de un solo sentido por carril); el cruce con conflicto llega en P3.4.
- **Rectas y giros en el nodo.** Los carriles son rectos: en el anillo el vehículo cambia de rumbo de golpe al pasar de carril. El IDM no frena por la curvatura porque no hay curvatura que medir; solo la anticipación de giro del seguidor reduce la velocidad antes del nodo.
- **Flota fuera de la escena de juego.** `TrafficFleet` no está integrada en Block 01 ni en la ventana del sandbox: vive en tests y en `--traffic-metrics`. No hay interacción con el coche del jugador, con los peatones ni con el daño.
- **Sin coche de emergencia.** El caso prioritario del entregable de P3 se implementa en P3.4.

## 3. Lo que este proyecto no pretende

- Competir con un estudio.
- Demostrar cómo está hecho GTA IV internamente.
- Producir contenido jugable comercializable basado en la propiedad intelectual de Rockstar.

## 4. Revisión

Este documento se actualiza al cerrar cada fase. Un límite que desaparezca se elimina con fecha y justificación; nunca se borra en silencio.
