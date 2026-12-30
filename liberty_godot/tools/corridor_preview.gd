extends SceneTree
## Vista previa de una pieza de MeshForge, en ventana Vulkan. Guarda un PNG por toma.
##   godot --path liberty_godot --resolution 1280x720 --script res://tools/corridor_preview.gd -- \
##     --build=res://scripts/corridor/archivo.gd:funcion --out=C:/ruta/prefijo \
##     --shots="30,12,60>0,8,0;5,1.7,20>0,4,0" [--night] [--lod=1]
## La función es estática: func nombre(forge: MeshForge, lod: int) -> void.

const Forge := preload("res://scripts/corridor/mesh_forge.gd")
const WorldMaterial := preload("res://scripts/corridor/corridor_material.gd")
const DAY_SKY := "res://assets/hdri/kloofendal_48d_partly_cloudy_puresky.hdr"
const NIGHT_SKY := "res://assets/hdri/qwantani_night_puresky.hdr"
const SETTLE := 12

var _shots: PackedStringArray = []
var _out := "user://preview"
var _night := false
var _camera: Camera3D = null
var _frame := 0
var _shot := 0


func _initialize() -> void:
	var build := ""
	var lod := 0
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--build="):
			build = arg.trim_prefix("--build=")
		elif arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		elif arg.begins_with("--shots="):
			_shots = arg.trim_prefix("--shots=").split(";", false)
		elif arg.begins_with("--lod="):
			lod = int(arg.trim_prefix("--lod="))
		elif arg == "--night":
			_night = true
	_add_stage()
	_add_piece(build, lod)


func _add_piece(build: String, lod: int) -> void:
	var cut := build.rfind(":")
	var script: GDScript = load(build.left(cut))
	var forge := Forge.new()
	var started := Time.get_ticks_msec()
	script.call(build.substr(cut + 1), forge, lod)
	var node := MeshInstance3D.new()
	node.mesh = forge.commit()
	# DayNight reescribe el uniforme night en cada cuadro.
	if root.has_node("DayNight"):
		root.get_node("DayNight").process_mode = Node.PROCESS_MODE_DISABLED
	WorldMaterial.set_night(1.0 if _night else 0.0)
	node.material_override = WorldMaterial.shared()
	root.add_child(node)
	print("PIEZA %s: %d vértices, %d ms, caja %s" % [build.get_file(), forge.vertex_count(),
			Time.get_ticks_msec() - started, node.get_aabb()])


func _add_stage() -> void:
	var floor_node := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(600.0, 600.0)
	floor_node.mesh = plane
	floor_node.position.y = -0.02
	var sand := StandardMaterial3D.new()
	sand.albedo_color = Color(0.42, 0.36, 0.28)
	floor_node.material_override = sand
	root.add_child(floor_node)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42.0, -35.0, 0.0)
	sun.light_color = Color(1.0, 0.9, 0.76) if not _night else Color(0.55, 0.65, 0.9)
	sun.light_energy = 1.7 if not _night else 0.08
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 200.0
	root.add_child(sun)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	var sky := PanoramaSkyMaterial.new()
	sky.panorama = load(NIGHT_SKY if _night else DAY_SKY)
	env.sky.sky_material = sky
	env.background_energy_multiplier = 1.0 if not _night else 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.ssao_enabled = true
	env.glow_enabled = _night
	var world := WorldEnvironment.new()
	world.environment = env
	root.add_child(world)
	_camera = Camera3D.new()
	_camera.far = 3000.0
	root.add_child(_camera)


func _process(_delta: float) -> bool:
	_frame += 1
	if _frame % SETTLE == 1:
		if _shot >= _shots.size():
			return true
		var pair := _shots[_shot].split(">")
		_camera.look_at_from_position(_vector(pair[0]), _vector(pair[1]))
	elif _frame % SETTLE == 0:
		var path := "%s_%d.png" % [_out, _shot]
		root.get_texture().get_image().save_png(path)
		print("TOMA ", path)
		_shot += 1
	return false


func _vector(text: String) -> Vector3:
	var parts := text.split_floats(",")
	return Vector3(parts[0], parts[1], parts[2])
