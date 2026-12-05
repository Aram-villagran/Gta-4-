# LIBERTY

Proyecto de reconstrucción técnica de la **arquitectura funcional** de un mundo abierto urbano, tomando Grand Theft Auto IV (Rockstar North, 2008) como objeto de estudio. No se reproduce el juego: se reconstruyen sus subsistemas, se documentan sus interacciones y se implementa una alternativa propia, medible y validada experimentalmente.

## Estado

**P3 — navegación y tráfico: en curso (P3.1–P3.3 completadas).** P2 quedó cerrada con el gate del 2026-12-05: vehículo con tren motriz, neumáticos, daño por zonas, entrada/salida y cámara, y Block 01 jugable (M1). P3 añade la red viaria con la manzana de prueba en cruz, el seguidor de carril sobre el vehículo real y una flota de 20 vehículos IA con modelo IDM. 73 tests en verde en Debug y Release. Ver [docs/ROADMAP.md](docs/ROADMAP.md) y [docs/CHANGELOG.md](docs/CHANGELOG.md).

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
| `liberty_sandbox.exe --vehicle` | Asentamiento, 0–100 km/h, frenada desde 50 km/h y radio de giro |
| `liberty_sandbox.exe --vehicle-damage` | Choque contra pared con el aviso de contactos real |
| `liberty_sandbox.exe --block01` | Block 01 jugable en cenital: WASD/flechas, E para entrar o salir |
| `liberty_sandbox.exe --block01-metrics` | 0–50 km/h, evitación del peatón y error de salida |
| `liberty_sandbox.exe --lane-metrics` | Seguimiento de carril, corrección lateral y límite de velocidad |
| `liberty_sandbox.exe --traffic-metrics` | 20 coches en recta y en anillo durante 10 min: separación, oscilación y colisiones |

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
