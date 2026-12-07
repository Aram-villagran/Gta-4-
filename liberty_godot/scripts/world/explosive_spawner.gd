extends Node3D
## Reparte barriles explosivos y surtidores de gasolina por las esquinas y
## callejones del distrito. Posiciones fijas: misma escena en cada ejecución.

const ExplosiveProp := preload("res://scripts/world/explosive_prop.gd")
const CityConfig := preload("res://scripts/world/city_config.gd")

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
const BARREL_HEIGHT := 0.55
const PUMP_HEIGHT := 0.85


func _ready() -> void:
	for i in BLOCKS.size():
		var block := BLOCKS[i]
		var origin := CityConfig.block_center(block.x, block.y)
		var center := Vector2(origin.x, origin.z)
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
	prop.position = Vector3(point.x, CityConfig.SIDEWALK_HEIGHT + lift, point.y)
	prop.rotation = Vector3(0.0, yaw, 0.0)
	add_child(prop)
