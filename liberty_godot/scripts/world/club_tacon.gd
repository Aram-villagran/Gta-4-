extends Node3D
## Fachada y seguridad de The Triangle: marquesina, neones rosa/rojo, alfombra
## roja, cordones de terciopelo y dos guardias con el rig humanoide. Con estrellas
## se entra libre (la casa es refugio); apuntar un arma activa una advertencia de
## 2 s y, si persiste, los guardias se vuelven hostiles y expulsan a golpes.

const ALERT_TIME := 2.0
const ENGAGE_RANGE := 6.0
const CALM_RANGE := 16.0
const STRIKE_RANGE := 2.6
const STRIKE_DAMAGE := 9.0
const STRIKE_INTERVAL := 1.1
const TriangleCast := preload("res://scripts/world/the_triangle_cast.gd")
const ANIM_STEP := 1.0 / 15.0

var _guards: Array[Node3D] = []
var _rigs: Array[Node3D] = []
var _anims: Array[AnimationPlayer] = []
var _anim_time := 0.0
var _glow := false
var _player = null
var _alert := 0.0
var _hostile := false
var _strike_timer := 0.0
var _warned := false


func setup(anchor: Vector3) -> void:
	add_to_group("club_security")
	position = anchor
	_build_facade()
	_build_guard(-1.7)
	_build_guard(1.7)


func _build_facade() -> void:
	_add_box("Marquee", Vector3(6.0, 0.9, 1.6), Vector3(0.0, 3.4, -1.2),
		PbrMaterials.metal())
	_add_emissive_strip(Vector3(5.6, 0.16, 0.08), Vector3(0.0, 3.0, -2.02),
		Color(1.0, 0.12, 0.45))
	_add_emissive_strip(Vector3(5.6, 0.08, 0.08), Vector3(0.0, 2.55, -2.02),
		Color(1.0, 0.25, 0.15))
	var sign_label := Label3D.new()
	sign_label.name = "TaconSign"
	sign_label.text = "THE TRIANGLE"
	sign_label.font_size = 96
	sign_label.modulate = Color(1.0, 0.25, 0.6)
	sign_label.outline_size = 14
	sign_label.outline_modulate = Color(0.1, 0.0, 0.05, 1.0)
	sign_label.position = Vector3(0.0, 3.45, -2.1)
	sign_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	add_child(sign_label)
	var carpet := _add_box("RedCarpet", Vector3(2.6, 0.04, 6.0),
		Vector3(0.0, 0.02, -4.6), PbrMaterials.concrete())
	var carpet_material := StandardMaterial3D.new()
	carpet_material.albedo_color = Color(0.45, 0.03, 0.06)
	carpet_material.roughness = 0.85
	(carpet.get_child(0) as MeshInstance3D).mesh.material = carpet_material
	for side in [-1.0, 1.0]:
		_add_post(float(side))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.2, 0.55)
	light.light_energy = 3.2
	light.omni_range = 9.0
	light.shadow_enabled = false
	light.position = Vector3(0.0, 3.2, -2.2)
	add_child(light)


## Poste de terciopelo con su cordón colgante y colisión sólida.
func _add_post(side: float) -> void:
	var post := StaticBody3D.new()
	post.name = "VelvetPost%d" % int(side)
	post.position = Vector3(side * 1.5, 0.5, -6.4)
	var pole := MeshInstance3D.new()
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = 0.035
	cylinder.bottom_radius = 0.05
	cylinder.height = 1.0
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.72, 0.55, 0.16)
	gold.metallic = 0.9
	gold.roughness = 0.25
	cylinder.material = gold
	pole.mesh = cylinder
	post.add_child(pole)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.08
	capsule.height = 1.0
	shape.shape = capsule
	post.add_child(shape)
	add_child(post)
	var rope := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(1.45, 0.01, 0.01)
	var velvet := StandardMaterial3D.new()
	velvet.albedo_color = Color(0.42, 0.02, 0.08)
	velvet.roughness = 0.9
	box.material = velvet
	rope.mesh = box
	rope.position = Vector3(side * 0.75, 1.0, -6.4)
	add_child(rope)


func _build_guard(side: float) -> void:
	var guard := Node3D.new()
	guard.name = "Guard%d" % int(side)
	guard.position = Vector3(side, 0.0, -2.4)
	var rig := TriangleCast.make_npc(false, TriangleCast.Role.GUARD)
	guard.add_child(rig)
	_rigs.append(rig)
	var anim := rig.get_node("Anim") as AnimationPlayer
	anim.play(TriangleCast.IDLE)
	anim.advance(0.0)
	_anims.append(anim)
	var shape := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.4
	capsule.height = 1.9
	shape.shape = capsule
	shape.position = Vector3(0.0, 0.95, 0.0)
	var solid := StaticBody3D.new()
	solid.name = "GuardBody"
	solid.add_child(shape)
	guard.add_child(solid)
	add_child(guard)
	_guards.append(guard)


func _process(delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
		if _player == null:
			return
	var distance: float = _player.global_position.distance_to(global_position)
	if distance <= CALM_RANGE:
		_animate(delta)
	if distance > CALM_RANGE:
		_alert = 0.0
		_hostile = false
		_warned = false
		_set_glow(false)
		return
	if _hostile:
		_strike_timer -= delta
		if distance <= STRIKE_RANGE and _strike_timer <= 0.0:
			_strike_timer = STRIKE_INTERVAL
			_strike()
			for anim in _anims:
				anim.play(TriangleCast.JAB, 0.1)
				anim.queue(TriangleCast.IDLE)
		return
	if distance > ENGAGE_RANGE or not _threat():
		_alert = maxf(_alert - delta, 0.0)
		return
	_alert += delta
	if _alert >= ALERT_TIME:
		_hostile = true
		_warned = true
		_set_glow(true)
		_raise_star()


## Amenaza visible: arma apuntando. Las estrellas no cierran la puerta.
func _threat() -> bool:
	var weapons = _player.get_node_or_null("WeaponSystem") if _player != null else null
	return weapons != null and bool(weapons.get("_aiming"))


func _raise_star() -> void:
	var wanted = get_node_or_null("/root/WantedManager")
	if wanted != null:
		wanted.set_stars(maxi(int(wanted.stars), 1))


func _strike() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var impulse: Vector3 = _player.global_position - global_position
	impulse.y = 0.4
	_player.take_damage(STRIKE_DAMAGE, impulse.normalized() * 6.0, false)


## Avance manual de las poses a 15 Hz, solo con el jugador cerca.
func _animate(delta: float) -> void:
	_anim_time += delta
	if _anim_time < ANIM_STEP:
		return
	for anim in _anims:
		anim.advance(_anim_time)
	_anim_time = 0.0


func _set_glow(active: bool) -> void:
	if active == _glow:
		return
	_glow = active
	for rig in _rigs:
		TriangleCast.paint(rig, TriangleCast.Role.HOSTILE if active else TriangleCast.Role.GUARD)


func is_hostile() -> bool:
	return _hostile


func alerted() -> bool:
	return _warned or _hostile


func guard_count() -> int:
	return _guards.size()


## Fuerza el estado hostil (pruebas y console).
func provoke() -> void:
	_hostile = true
	_warned = true
	_set_glow(true)


func calm() -> void:
	_hostile = false
	_alert = 0.0
	_warned = true
	_set_glow(false)


func _add_box(box_name: String, size: Vector3, position3: Vector3,
		material: Material) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = box_name
	body.position = position3
	var mesh := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	box.material = material
	mesh.mesh = box
	body.add_child(mesh)
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	body.add_child(shape)
	add_child(body)
	return body


func _add_emissive_strip(size: Vector3, position3: Vector3, color: Color) -> void:
	var strip := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.albedo_color = color
	material.emission_enabled = true
	material.emission = color
	material.emission_energy_multiplier = 4.0
	box.material = material
	strip.mesh = box
	strip.position = position3
	add_child(strip)
