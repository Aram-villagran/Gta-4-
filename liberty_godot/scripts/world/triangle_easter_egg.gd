extends Node3D
## The Triangle: única entrada, una puerta de servicio en un callejón de Juárez con una
## lámpara tenue. Sin rótulo: solo abre de noche, con cero estrellas y desarmado.
##
## Estado: un único entero escalar `_stage` (0 sin descubrir, 1 descubierta).
## Cada consulta es O(1) y no asigna memoria: distancias al cuadrado, lecturas
## de autoloads y constantes de texto. No hay _process ni barridos por cuadro.

const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")
const WantedSystem := preload("res://scripts/ai/wanted_system.gd")

const RANGE := 3.0
const RANGE_SQ := RANGE * RANGE
const NIGHT_MIN := WantedSystem.NIGHT_MIN
## El muro del callejón corre de norte a sur y la puerta mira al oeste.
const FACING := PI * 0.5
const PROMPT_HINT := "E — Un triángulo grabado en la puerta de servicio"
const PROMPT_OPEN := "E — Entrar por la puerta de servicio de The Triangle"
const PROMPT_LOCKED := "Servicio: vuelve de noche, sin reporte policial y desarmado"
const LINE_HINT := "Bajo el polvo hay un triángulo. La puerta cede por dentro."
const LINE_LOCKED := "La puerta no se mueve. Le han dicho quien puede pasar."

## 0 = oculta sin descubrir, 1 = descubierta. Nunca se crean otros estados.
var _stage := 0
var _day_night: Node = null
var _wanted: Node = null
var _weapons: Node = null
var _weapons_owner = null


func setup(anchor: Vector3) -> void:
	position = anchor
	rotation.y = FACING


func _ready() -> void:
	add_to_group(&"interactables")
	add_to_group(&"club_entrance")
	_day_night = get_node_or_null("/root/DayNight")
	_wanted = get_node_or_null("/root/WantedManager")
	_build_door()
	_build_lamp()


## Texto del HUD, o "" si el jugador está lejos.
func get_prompt(player) -> String:
	if player == null or not is_instance_valid(player):
		return ""
	if player.global_position.distance_squared_to(global_position) > RANGE_SQ:
		return ""
	if _stage == 0:
		return PROMPT_HINT
	return PROMPT_OPEN if _can_enter(player) else PROMPT_LOCKED


## Primera pulsación revela la puerta, la segunda entra si se cumple la regla.
func interact(player) -> String:
	if player == null or not is_instance_valid(player):
		return ""
	if player.global_position.distance_squared_to(global_position) > RANGE_SQ:
		return ""
	if _stage == 0:
		_stage = 1
		return LINE_HINT
	if not _can_enter(player):
		return LINE_LOCKED
	var manager = get_tree().current_scene
	if manager == null or not manager.has_method("_enter_club"):
		return LINE_LOCKED
	manager.call("_enter_club")
	return ""


## Regla de la casa, todo escalar: noche cerrada, sin búsqueda y sin armas.
func _can_enter(player) -> bool:
	if _day_night == null:
		return false
	var stars := int(_wanted.get("stars")) if _wanted != null else 0
	return WantedSystem.allows_night_access(float(_day_night.get("night_factor")),
		stars, _weapon_slot(player) == WeaponSlots.UNARMED)


func _weapon_slot(player) -> int:
	if _weapons == null or _weapons_owner != player or not is_instance_valid(_weapons):
		_weapons_owner = player
		_weapons = player.get_node_or_null("WeaponSystem")
	if _weapons == null:
		return WeaponSlots.UNARMED
	return int(_weapons.current_slot())


## Hoja metálica y una marca discreta, una malla cada una, sin sombras.
func _build_door() -> void:
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.07, 0.08, 0.09)
	dark.roughness = 0.7
	var door := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.4, 2.4, 0.12)
	box.material = dark
	door.name = "ServiceDoor"
	door.mesh = box
	door.position = Vector3(0.0, 1.2, 0.0)
	door.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(door)
	var glow := StandardMaterial3D.new()
	glow.albedo_color = Color(0.05, 0.05, 0.06)
	glow.emission_enabled = true
	glow.emission = Color(0.2, 0.85, 0.7)
	glow.emission_energy_multiplier = 1.4
	var mark := MeshInstance3D.new()
	var strip := BoxMesh.new()
	strip.size = Vector3(0.55, 0.06, 0.04)
	strip.material = glow
	mark.name = "TriangleMark"
	mark.mesh = strip
	mark.position = Vector3(0.0, 2.15, -0.08)
	mark.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mark)


## Aplique tenue sobre la puerta, el ciclo de día y noche lo enciende.
func _build_lamp() -> void:
	var lamp := OmniLight3D.new()
	lamp.name = "ServiceLamp"
	lamp.light_color = Color(1.0, 0.72, 0.42)
	lamp.light_energy = 0.7
	lamp.omni_range = 4.5
	lamp.shadow_enabled = false
	lamp.distance_fade_enabled = true
	lamp.distance_fade_begin = 40.0
	lamp.distance_fade_length = 10.0
	lamp.position = Vector3(0.0, 2.7, -0.45)
	lamp.add_to_group(&"night_lights")
	add_child(lamp)
