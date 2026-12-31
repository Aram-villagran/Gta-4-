extends RigidBody3D
## Cuerpo físico reutilizable (restos, granadas, molotov): vive siempre en el árbol.
## Aparcado queda congelado, invisible y sin capas, así que no cuesta física.

const FxPool := preload("res://scripts/visual/fx_pool.gd")
const PARKED_AT := Vector3(0.0, -400.0, 0.0)

## Qué hacer al agotarse el tiempo o, si `on_touch`, al tocar algo.
var on_end := Callable()
var on_touch := false
var active := false
var _left := 0.0


## Siguiente cuerpo de la reserva `pool`. Si alguien de fuera lo liberó, se repone.
static func take(pool: Array, turn: int, build: Callable) -> RigidBody3D:
	var slot := turn % pool.size()
	if not is_instance_valid(pool[slot]):
		pool[slot] = build.call()
		FxPool.shared().add_child(pool[slot])
	return pool[slot]


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_ON
	if contact_monitor:
		body_entered.connect(_on_touched)
	_park()


## Suelta el cuerpo en `world` durante `seconds`.
func launch(world: Transform3D, seconds: float, speed: Vector3, spin: Vector3) -> void:
	freeze = false
	global_transform = world
	reset_physics_interpolation()
	collision_layer = 1
	collision_mask = 1
	linear_velocity = speed
	angular_velocity = spin
	sleeping = false
	visible = true
	active = true
	_left = seconds
	set_physics_process(true)


## Fin del uso: avisa una sola vez y vuelve a la reserva fuera del paso de física.
func finish() -> void:
	if not active:
		return
	active = false
	var done := on_end
	on_end = Callable()
	_park.call_deferred()
	if done.is_valid():
		done.call(global_position)


func _physics_process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		finish()


func _on_touched(_other: Node) -> void:
	if on_touch:
		finish()


func _park() -> void:
	# Relanzado antes de que llegara este aviso diferido: ya no toca aparcarlo.
	if active:
		return
	visible = false
	set_physics_process(false)
	collision_layer = 0
	collision_mask = 0
	freeze = true
	global_position = PARKED_AT
	reset_physics_interpolation()
