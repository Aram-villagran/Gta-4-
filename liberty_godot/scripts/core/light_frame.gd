extends RefCounted
## Reparte el trabajo entre cuadros: a 120 FPS la física (60 Hz) cae en uno de cada
## dos, y lo que no depende de ella se hace en el otro para que ninguno se pase.

## Cuadros seguidos con física a partir de los cuales ya no hay cuadro ligero que esperar.
const PATIENCE := 3

static var _frame := -1
static var _ticks := -1
static var _light := true
static var _streak := 0


## true en los cuadros sin física, y en todos cuando la física cae en cada uno.
static func now() -> bool:
	var frame := Engine.get_process_frames()
	if frame == _frame:
		return _light
	_frame = frame
	var ticks := Engine.get_physics_frames()
	_streak = _streak + 1 if ticks != _ticks else 0
	_light = _streak == 0 or _streak >= PATIENCE
	_ticks = ticks
	return _light


## Para los Timer: si el cuadro ya lleva física, la tarea espera al siguiente.
static func run(task: Callable) -> void:
	if not now():
		await (Engine.get_main_loop() as SceneTree).process_frame
	if task.is_valid():
		task.call()
