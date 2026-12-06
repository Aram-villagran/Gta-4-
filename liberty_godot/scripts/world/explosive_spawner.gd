extends Node3D
## Reparte barriles explosivos y surtidores de gasolina por las esquinas y
## callejones del distrito. Posiciones fijas: misma escena en cada ejecución.

const ExplosiveProp := preload("res://scripts/world/explosive_prop.gd")

const BLOCKS: Array[Vector2i] = [
	Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(3, 0),
	Vector2i(0, 1), Vector2i(2, 1), Vector2i(1, 2), Vector2i(3, 2),
]
const CORNERS: Array[Vector2] = [
	Vector2(16.4, 16.4), Vector2(-16.4, 16.4),
	Vector2(16.4, -16.4), Vector2(-16.4, -16.4),
]
const ALLEYS: Array[Vector2] = [
	Vector2(17.2, 5.5), Vector2(-17.2, -5.5),
	Vector2(5.5, 17.2), Vector2(-5.5, -17.2),
]
const BLOCK_X: Array[float] = [-75.0, -25.0, 25.0, 75.0]
const BLOCK_Z: Array[float] = [-50.0, 0.0, 50.0]
const SIDEWALK_Y := 0.18
const BARREL_HEIGHT := 0.55
const PUMP_HEIGHT := 0.85


func _ready() -> void:
	for i in BLOCKS.size():
		var block := BLOCKS[i]
		var center := Vector2(BLOCK_X[block.x], BLOCK_Z[block.y])
		_spawn("barrel", center + CORNERS[i % CORNERS.size()], i * 0.7)
		_spawn("barrel", center + CORNERS[(i + 2) % CORNERS.size()],
			i * 0.7 + 0.4)
		if i % 2 == 0:
			_spawn("pump", center + ALLEYS[i % ALLEYS.size()], 0.0)


func _spawn(kind: String, point: Vector2, yaw: float) -> void:
	var prop := ExplosiveProp.new()
	var label := "Barrel" if kind == "barrel" else "Pump"
	prop.name = "%s_%d" % [label, get_child_count()]
	prop.configure(kind)
	var lift := BARREL_HEIGHT if kind == "barrel" else PUMP_HEIGHT
	prop.position = Vector3(point.x, SIDEWALK_Y + lift, point.y)
	prop.rotation = Vector3(0.0, yaw, 0.0)
	add_child(prop)
