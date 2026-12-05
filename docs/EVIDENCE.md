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

### EV-M-005 — Daño por zonas y transiciones (P2.4)

```
ID:            EV-M-005
Subsistema:    Vehículos (daño), interacción jugador-vehículo, cámara de conducción
Hipótesis:     Un choque frontal a velocidad de carretera produce daño de zona
               medible y efectos monótonos sobre dirección y adherencia; la
               entrada y salida del jugador conserva posiciones con error
               menor de 2 cm, y la cámara de conducción queda detrás del
               vehículo y no atraviesa geometría.
Condiciones:   Windows 11, MSVC 19.44, build Debug y Release, Jolt 5.7,
               paso fijo 1/60 s, Jolt en precision simple (RVec3 == Vec3).
Procedimiento: (1) CTest completo en ambos perfiles (58 casos). (2) Banco
               --vehicle-damage: suelo plano, pared a 40 m y acelerador a
               fondo; el aviso de contactos de PhysicsWorld llama a
               VehicleController::handle_contact, que traduce el punto al
               marco local y asigna zona. (3) Tests de daño unitarios y de
               integración: umbral, saturación, mapeo de zonas por punto
               local, motor dañado frente a sano a los 4 s, desvío de
               dirección por lado. (4) Test de entrada/salida: jugador junto
               a la puerta, entrada, comprobación de que la cápsula inactiva
               no se mueve, salida y distancia al punto de puerta tras un
               paso. (5) Tests de cámara: posición detrás, pared trasera y
               retardo de guiñada ante un giro de 90 grados.
Resultado:     58/58 tests en ambos perfiles.
               Choque: impacto a 58,1 km/h, zona frontal 0,35, steer_scale
               0,79; motor, trasera y laterales sin daño (el golpe fue
               centrado y de frente).
               Métricas P2.1-P2.3 sin cambios con daño nulo: 0-100 = 8,32 s,
               frenada = 11,872 m, radio = 3,80 m (+0,1 %).
               Salida del vehículo: error horizontal < 0,02 m y cápsula
               apoyada a 0,90 m del suelo tras un paso.
Interpretacion: El daño se genera desde el contacto real de Jolt, no desde un
               script; el impacto a 58 km/h deja la dirección recortada un
               21 % sin tocar el par, coherente con un golpe frontal centrado.
               Las transformadas se incluyen en el evento de contacto porque
               consultar el mundo durante el aviso viola el bloqueo de Jolt
               (assert de prioridad de cerrojo reproducido antes de la
               corrección).
Alternativas:  Solo se ensaya un choque frontal centrado; impactos laterales
               y traseros se cubren con tests sintéticos de zona, no con
               física real. Sin deformación visual ni reparación. La
               calibración de las constantes de efecto contra el original
               sigue pendiente (EV-E-004).
Confianza:     OBSERVADO
Estado:        cerrada para estos escenarios
Siguiente:     P2.5 (integracion de Block 01); medicion Tracy del vehiculo.
```

### EV-M-006 — Block 01: calle, coche, peatón y cámara (P2.5, M1)

```
ID:            EV-M-006
Subsistema:    Block 01 (integración), peatón provisional, cámara
Hipótesis:     En la manzana, un peatón que cruza cede el paso a un coche
               lanzado entre 15 y 70 km/h en al menos 95 de 100 semillas sin
               solaparse con él, el coche se conduce desde el aparcamiento
               con la cámara detrás y el jugador vuelve a aparecer en la
               puerta con error menor de 2 cm; dos ejecuciones del mismo
               guion producen estado idéntico.
Condiciones:   Windows 11, MSVC 19.44, build Debug y Release, Jolt 5.7,
               paso fijo 1/60 s, GLM 1.0.3, sin entrada de acelerador tras
               el lanzamiento inicial en el escenario de evitación.
Procedimiento: (1) Tests [pedestrian]: 100 semillas con velocidad uniforme
               15-70 km/h y desplazamiento inicial de 0 a 4 m; en cada paso
               se comprueba el OBB del coche contra la cápsula del peatón en
               el marco del chasis y se exige que el peatón complete el
               cruce después de que el coche pase. (2) Test [pedestrian] de
               cede y reanuda: coche parado sin amenaza, después lanzado a
               12 m/s; el peatón debe retroceder a la acera. (3) Test [block01]:
               asentar, entrar, acelerar 2 s, frenar, comprobar la cámara
               detrás y salir. (4) Test [block01] de determinismo: dos
               ejecuciones del mismo guion comparan posición y rumbo del
               coche, velocidad, jugador, ambos peatones y cámara. (5) Banco
               --block01-metrics con 0-50 km/h, distancia mínima al peatón,
               frenada final y error de salida.
Resultado:     62/62 tests en ambos perfiles.
               Evitación: 100/100 semillas; distancia mínima centro a centro
               2,09 m.
               Block 01: 0-50 km/h = 3,92 s, el peatón cede, distancia
               mínima al peatón 5,92 m, parada a |v| <= 1 km/h, error de
               salida 0,004 m.
               Determinismo: estado final idéntico bit a bit en las dos
               ejecuciones dentro del mismo binario.
Interpretacion: La regla de cede (tiempo hasta el choque con línea de visión
               e histéresis) basta para evitar el atropello a todas las
               velocidades probadas aunque el peatón solo retroceda
               caminando: en el peor caso el coche pasa a 2,09 m del centro
               del peatón sin tocarlo. El banco mide una distancia mayor
               (5,92 m) porque el coche arranca desde el aparcamiento y el
               cruce queda más lejos del punto de paso. Las métricas
               P2.1-P2.4 no cambian.
Alternativas:  El peatón no percibe, no recuerda y no planifica: es una regla
               de un solo vehículo con ruta fija, no la IA de P4. No hay
               animación ni esqueleto. La vista --block01 es cenital 2D; no
               valida nada de presentación.
Confianza:     OBSERVADO
Estado:        cerrada para estos escenarios
Siguiente:     Gate de P2 (aprobado el 2026-12-05); medicion Tracy del vehiculo
               hecha en P2.5.
```

### EV-M-007 — Red viaria: carriles, conexiones y manzana en cruz (P3.1)

```
ID:            EV-M-007
Subsistema:    Navegacion (red viaria)
Hipotesis:     Una red de nodos y carriles rectos con desplazamiento lateral,
               longitud y limite de velocidad basta para colocar un coche con
               punto y rumbo en cualquier posicion de un carril, solo conecta
               carriles contiguos y describe una manzana en cruz sin ambiguedad
               geometrica.
Condiciones:   Windows 11, MSVC 19.44, build Debug y Release, C++20, GLM
               1.0.3, paso fijo 1/60 s (no interviene en estas pruebas).
Procedimiento: Tests [road] (prefijo red:): (1) carril recto de 40 m con
               punto medio, acotado de s fuera de rango y desplazamiento
               lateral positivo; (2) carril hacia +X con desplazamiento -1,75 m
               comprobado contra su lado derecho y su rumbo pi/2; (3) reglas de
               conexion: consigo mismo, con un carril no contiguo y con un
               carril contiguo, comprobando lista de continuaciones; (4)
               make_cross(40): recuento de nodos y carriles, reparto de
               continuaciones, longitud y rumbo de los 8 carriles y separacion
               de 3,5 m entre los dos sentidos del brazo norte.
Resultado:     66/66 tests en ambos perfiles; 4 casos y 42 aserciones nuevas.
               make_cross(40): 5 nodos, 8 carriles, 4 continuaciones rectas y
               4 salidas; los 8 rumbos coinciden con la direccion geometrica
               con error < 1e-3; separacion de sentidos 3,5 m.
Interpretacion: La red cubre lo necesario para P3.2 (seguimiento de carril):
               cualquier punto de un carril tiene posicion y rumbo sin estado
               adicional. Las conexiones contiguas son la unica transicion
               valida, lo que deja los giros como responsabilidad explicita de
               la FSM de interseccion (P3.4). El modelo es recto y sin curvas:
               un giro cambia el rumbo de golpe en el nodo.
Alternativas:  Las curvas, los carriles de giro, el ancho por carril, la
               jerarquia de vias y las rutas origen-destino quedan fuera de
               P3.1. No se usa un modelo de spline porque ninguna subfase de
               P3 lo requiere todavia.
Confianza:     OBSERVADO
Estado:        P3.1 cerrada
Siguiente:     P3.2 - seguimiento de carril.
```

### EV-M-008 — Seguimiento de carril con el vehículo real (P3.2)

```
ID:            EV-M-008
Subsistema:    Navegacion (seguimiento de carril)
Hipotesis:     Un controlador de persecucion pura sobre el carril, con mira
               proporcional a la velocidad y control de velocidad contra el
               limite del carril, mantiene el vehiculo dentro de 0,9 m del eje,
               corrige un desplazamiento lateral de 1,2 m en menos de 4 s,
               pasa al carril siguiente en el cruce y no supera el limite de
               velocidad.
Condiciones:   Windows 11, MSVC 19.44, Debug y Release, Jolt 5.7, paso fijo
               1/60 s, manzana make_cross(40), configuracion de vehiculo por
               defecto, suelo plano.
Procedimiento: (1) Tests [lane] y banco --lane-metrics: carril norte desde 8 m
               hasta pasar al carril de continuacion, registrando la desviacion
               lateral maxima. (2) Arranque 1,2 m a la izquierda del eje y
               correccion durante 4 s. (3) Carril recto de 220 m con limite
               8 m/s durante 10 s. (4) El mismo carril con limite por defecto y
               override externo de 5 m/s.
Resultado:     70/70 tests en ambos perfiles. Banco identico en Debug y
               Release: desviacion maxima 0,00 m, cruce en 4,35 s; error
               lateral de 1,20 m reducido a 0,08 m; con limite 8 m/s, maximo y
               final 7,98 m/s; con override 5 m/s, velocidad final 5 +- 1 m/s.
Interpretacion: El seguimiento recto no necesito correccion (el coche arranca
               alineado y el carril es recto, de ahi 0,00 m), pero la prueba de
               desplazamiento demuestra que la direccion corrige de verdad: el
               error baja 15 veces en 4 s. El control de velocidad llega al
               limite sin sobrepasarlo porque el freno actua antes de superarlo.
               La transicion de carril solo evalua continuaciones rectas.
Alternativas:  No hay curvas, ni feedback de error lateral explicito, ni
               anticipacion del giro: la mira basta para estos carriles. La
               eleccion de giro en una interseccion queda para P3.4 y la
               distancia de seguridad para P3.3.
Confianza:     OBSERVADO
Estado:        P3.2 cerrada
Siguiente:     P3.3 - IDM y flota de 20 vehiculos.
```

### EV-M-009 — Flota de tráfico: seguimiento IDM sin colisiones (P3.3)

```
ID:            EV-M-009
Subsistema:    Trafico (flota de vehiculos IA)
Hipotesis:     Un modelo IDM acoplado al seguidor de carril mantiene una
               separacion de equilibrio estable en un platon y sostiene veinte
               vehiculos sobre la red durante diez minutos de simulacion sin
               solapamientos, tanto en recta como con giros en el anillo.
Condiciones:   Windows 11, MSVC 19.44, Debug y Release, Jolt 5.7, paso fijo
               1/60 s, configuracion de vehiculo por defecto; recta de 20 km
               con carril a 13,9 m/s y anillo make_ring(100) con cuatro
               carriles de 100 m; suelo plano.
Procedimiento: (1) Tests [traffic]: equilibrio del IDM sin lider, a la
               velocidad deseada con separacion de equilibrio y con separacion
               nula; platon de dos coches en un carril de 10 km, 240 s de
               rodaje y 60 s de medida de la separacion libre; veinte coches
               (5 por carril) en el anillo durante 90 s. (2) Banco
               --traffic-metrics: veinte coches en recta durante 10 minutos y
               veinte coches en el anillo durante 10 minutos, registrando la
               distancia minima entre centros de cualquier pareja, la
               oscilacion de la separacion en el ultimo minuto, la velocidad
               media y los cambios de carril.
Resultado:     73/73 tests en ambos perfiles. Banco identico en Debug y
               Release: recta con separacion minima entre centros 19,78 m,
               separacion libre en regimen 48,58 m, oscilacion 4,2 % y
               velocidad media 13,41 m/s; anillo con separacion minima 14,35 m,
               velocidad media 7,60 m/s y 924 cambios de carril.
Interpretacion: La separacion de equilibrio del IDM a 13,4 m/s es de unos 48 m
               libres, muy por encima de los 20 m con los que arranca el
               platon: la cola se abre de forma monotona durante la primera
               parte del recorrido y el ultimo minuto ya oscila solo un 4,2 %,
               lo que confirma la estabilidad del acoplamiento. En el anillo la
               densidad (20 coches en 400 m, 20 m entre centros) impide que el
               limite del carril sea el mando: la flota se autolimita a
               7,60 m/s por el termino de interaccion y no se produce ningun
               contacto. La distancia minima de 14,35 m en el anillo es mayor
               que la del arranque porque los coches se distribuyen por la
               ruta al cruzar los nodos.
Alternativas:  Sin semaforos, prioridades de giro, adelantamientos ni coches
               de emergencia: la FSM de interseccion (P3.4) es la que decidira
               quien pasa y cuando. El lider se busca por ruta hasta 8 saltos y
               no por particion espacial, lo que basta para 20 coches pero no
               escala: el LOD de simulacion de P3.5 atacara ese coste. No hay
               integracion de la flota en Block 01 todavia.
Confianza:     OBSERVADO
Estado:        P3.3 cerrada
Siguiente:     P3.4 - intersecciones y semaforos.
```

## 8. Errores conocidos del registro

Ninguno todavía. Toda corrección se anota con fecha y motivo, sin borrar la entrada original.