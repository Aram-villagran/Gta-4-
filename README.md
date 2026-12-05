# LIBERTY

Proyecto de reconstrucción técnica de la **arquitectura funcional** de un mundo abierto urbano, tomando Grand Theft Auto IV (Rockstar North, 2008) como objeto de estudio. No se reproduce el juego: se reconstruyen sus subsistemas, se documentan sus interacciones y se implementa una alternativa propia, medible y validada experimentalmente.

## Estado

**P1 — mundo y física: criterios de salida cumplidos, pendiente de gate.** Existen núcleo determinista, física sobre Jolt 5.7, jugador-cápsula, cámara con colisión, escena visual mínima y 32 tests en verde en Debug y Release. Ver [docs/ROADMAP.md](docs/ROADMAP.md) y [docs/CHANGELOG.md](docs/CHANGELOG.md).

## Compilación y uso

Requisitos: Windows, Visual Studio 2022 Build Tools con workload C++, CMake ≥ 3.25 y vcpkg con `VCPKG_ROOT` definido.

```powershell
cmake --preset windows
cmake --build --preset debug
ctest --test-dir out/build/windows -C Debug --output-on-failure
```

Modos del sandbox:

| Comando | Qué hace |
|---|---|
| `liberty_sandbox.exe` | Ventana con bucle fijo, jobs y eventos |
| `liberty_sandbox.exe --headless 10` | 600 pasos deterministas y comprobación de cero asignaciones |
| `liberty_sandbox.exe --physics` | CCD 100/100 y estrés de 200 cuerpos con p50/p99 |
| `liberty_sandbox.exe --scene --window-seconds 10` | Escena cenital con suelo, pared, cajas y esfera |
| `liberty_sandbox.exe --camera-stress` | Recorrido de cámara de 30 min; falla si penetra más de 5 cm |

## Principios

1. **No inventar.** Cada afirmación lleva etiqueta: `[CONFIRMADO]`, `[OBSERVADO]`, `[INFERIDO]`, `[PROPUESTO]`, `[DESCONOCIDO]`.
2. **Ningún dato propietario.** Sin código, arte, audio ni texto de GTA IV. Solo comportamiento observable y documentación pública.
3. **Métricas antes que impresiones.** Cada sistema tiene criterios de aceptación numéricos.
4. **Progreso = sistemas integrados y validados**, no líneas de código ni demos visuales.

## Decisiones aprobadas (sesión 0)

- Alcance: arquitectura funcional + vertical slice medible, no recreación del juego.
- Stack: C++20 + Jolt Physics + EnTT, motor propio.
- Ritmo: fases con entregables cada 4–6 semanas y gate de aprobación en cada cambio arquitectónico.

## Documentación

| Documento | Contenido |
|---|---|
| [docs/RESEARCH.md](docs/RESEARCH.md) | Contexto histórico y tecnológico de GTA IV, fuentes, incógnitas |
| [docs/EVIDENCE.md](docs/EVIDENCE.md) | Protocolo y registro de evidencias experimentales |
| [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) | Capas, ciclo de ejecución, hilos, memoria, ECS, eventos |
| [docs/SYSTEMS.md](docs/SYSTEMS.md) | Descomposición funcional: 20 subsistemas |
| [docs/ROADMAP.md](docs/ROADMAP.md) | Fases, entregables y criterios de salida |
| [docs/DECISIONS.md](docs/DECISIONS.md) | Registro de decisiones de arquitectura (ADR) |
| [docs/TESTING.md](docs/TESTING.md) | Estrategia de pruebas y catálogo de escenarios |
| [docs/PERFORMANCE.md](docs/PERFORMANCE.md) | Presupuestos de rendimiento y metodología |
| [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md) | Qué no se reproduce y por qué |
| [docs/CHANGELOG.md](docs/CHANGELOG.md) | Historial de cambios |

## Licencia

Código: por definir (probablemente MIT). Recursos: solo propios o CC0, registrados en `assets/LICENSES.md` cuando exista. Ningún recurso de Rockstar Games se distribuye ni se extrae.
