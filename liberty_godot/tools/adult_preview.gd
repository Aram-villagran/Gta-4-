extends SceneTree

const BB := preload("res://scripts/adult/body_builder.gd")
const VT := preload("res://scripts/adult/variant_table.gd")
const SM := preload("res://scripts/adult/soft_body_modifier.gd")
const GAP := 0.50
const HANG_F := 0.74
const HANG_B := 1.06
const XOFF := 0.25
const SWAY := 6.0

var _cam: Camera3D
var _mods: Array = []
var _t := 0.0

func _initialize() -> void:
	var root := Node3D.new()
	get_root().add_child(root)
	_world(root)
	var bb := BB.new()
	var i := 0
	while i < VT.count():
		var d: Dictionary = VT.get_variant(i)
		var col := i % VT.COLS
		var x := (float(col) - 2.5) * GAP
		var at := Vector3(x, HANG_F, 0.36)
		if d.kind == 1:
			at = Vector3(x + XOFF, HANG_B, -0.36)
		var body := CharacterBody3D.new()
		body.position = at
		body.rotation.y = PI * 0.5
		root.add_child(body)
		var skel := Skeleton3D.new()
		body.add_child(skel)
		skel.add_bone("top")
		skel.add_bone("pole")
		skel.set_bone_parent(1, 0)
		skel.set_bone_rest(1, Transform3D(Basis(), Vector3.ZERO))
		skel.reset_bone_poses()
		var mi := MeshInstance3D.new()
		mi.mesh = bb.build_volume(d.kind, d.r, d.h, d.n, d.c, Vector3.ZERO)
		mi.material_override = _mat()
		mi.skeleton = NodePath("..")
		skel.add_child(mi)
		var mod := SM.new()
		mod.frequency = 0.9
		mod.max_deg = 14.0
		skel.add_child(mod)
		var soft: Array[int] = [1]
		mod.configure(skel, soft)
		_mods.append([mod, float(i) * 0.7, body])
		i += 1
	_cam = Camera3D.new()
	_cam.fov = 55.0
	_cam.position = Vector3(0.0, 0.78, 2.55)
	root.add_child(_cam)
	# En _initialize la escena aún no entra al árbol: look_at() falla, este no.
	_cam.look_at_from_position(_cam.position, Vector3(0.0, 0.55, 0.0), Vector3.UP)

func _world(root: Node3D) -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.33, 0.34, 0.36)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.62, 0.64, 0.68)
	env.ambient_light_energy = 0.55
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var floor_mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(10.0, 10.0)
	floor_mi.mesh = pm
	floor_mi.material_override = _mat(Color(0.20, 0.21, 0.23))
	root.add_child(floor_mi)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-52.0, -34.0, 0.0)
	key.light_energy = 1.15
	root.add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(0.0, 1.35, 1.05)
	fill.light_energy = 3.2
	fill.omni_range = 6.5
	root.add_child(fill)
	var lab := Label.new()
	lab.text = "resorte en el polo, hueso blando 1, fase por columna  -  12 piezas  -  Esc cierra"
	lab.position = Vector2(18.0, 14.0)
	var cl := CanvasLayer.new()
	cl.add_child(lab)
	root.add_child(cl)

func _mat(c := Color(0.78, 0.76, 0.74)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.55
	m.metallic = 0.0
	return m

func _process(d: float) -> bool:
	_t += d
	for e in _mods:
		e[0].pulse(4.0 * sin(_t * 2.0 + e[1]))
		e[2].velocity = e[2].global_transform.basis.z * (SWAY * sin(_t * 2.0 + e[1]))
	return Input.is_key_pressed(KEY_ESCAPE)
