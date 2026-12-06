extends RefCounted
## Coloca y construye el mobiliario destruible del distrito: hidrantes,
## semáforos, ventanales de planta baja y tiras de clavos.

const HydrantScript := preload("res://scripts/world/hydrant.gd")
const TrafficLightScript := preload("res://scripts/world/traffic_light.gd")
const WindowScript := preload("res://scripts/world/breakable_window.gd")
const SpikeScript := preload("res://scripts/world/spike_strip.gd")

const COLS := 4
const ROWS := 3
const SIDEWALK_Y := 0.18


static func populate(parent: Node3D) -> void:
	for col in COLS:
		for row in ROWS:
			var center := Vector3(-75.0 + col * 50.0, 0.0, -50.0 + row * 50.0)
			_spawn_hydrant(parent, center + Vector3(17.2, SIDEWALK_Y, 17.2))
			if not (col == 2 and row == 1):
				_spawn_window(parent, center + Vector3(-13.0, 0.0, -15.15))
				_spawn_window(parent, center + Vector3(-5.0, 0.0, -15.15))
	for i in 5:
		for j in 4:
			if (i + j) % 2 == 0:
				_spawn_light(parent, Vector3(-100.0 + i * 50.0 + 7.4,
					SIDEWALK_Y, -75.0 + j * 50.0 + 7.4))
	_spawn_spikes(parent, Vector3(-50.0, 0.02, -12.0), 0.0)
	_spawn_spikes(parent, Vector3(50.0, 0.02, 30.0), PI * 0.5)
	_spawn_spikes(parent, Vector3(0.0, 0.02, -40.0), 0.0)


static func _spawn_hydrant(parent: Node3D, position3: Vector3) -> Node3D:
	var body := StaticBody3D.new()
	body.name = "Hydrant"
	body.set_script(HydrantScript)
	body.position = position3

	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.62, 0.08, 0.06)
	material.metallic = 0.35
	material.roughness = 0.5
	var barrel := MeshInstance3D.new()
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.20
	mesh.bottom_radius = 0.24
	mesh.height = 0.75
	mesh.material = material
	barrel.mesh = mesh
	barrel.position = Vector3(0.0, 0.45, 0.0)
	body.add_child(barrel)

	var cap := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = 0.18
	sphere.height = 0.3
	sphere.material = material
	cap.mesh = sphere
	cap.position = Vector3(0.0, 0.86, 0.0)
	body.add_child(cap)

	var nozzle := MeshInstance3D.new()
	var nozzle_mesh := CylinderMesh.new()
	nozzle_mesh.top_radius = 0.08
	nozzle_mesh.bottom_radius = 0.08
	nozzle_mesh.height = 0.5
	nozzle_mesh.material = material
	nozzle.mesh = nozzle_mesh
	nozzle.rotation = Vector3(0.0, 0.0, PI * 0.5)
	nozzle.position = Vector3(0.0, 0.55, 0.0)
	body.add_child(nozzle)

	var shape := CylinderShape3D.new()
	shape.radius = 0.26
	shape.height = 0.95
	var collision := CollisionShape3D.new()
	collision.shape = shape
	collision.position = Vector3(0.0, 0.48, 0.0)
	body.add_child(collision)
	parent.add_child(body)
	return body


static func _spawn_window(parent: Node3D, position3: Vector3) -> Node3D:
	var body := StaticBody3D.new()
	body.name = "BreakableWindow"
	body.set_script(WindowScript)
	body.position = position3 + Vector3(0.0, 1.6, 0.0)

	var size := Vector3(3.4, 1.8, 0.08)
	var mesh := BoxMesh.new()
	mesh.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.32, 0.4, 0.75)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.metallic = 0.5
	material.roughness = 0.08
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	body.add_child(instance)

	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = shape
	body.add_child(collision)
	parent.add_child(body)
	return body


static func _spawn_light(parent: Node3D, position3: Vector3) -> Node3D:
	var light := RigidBody3D.new()
	light.name = "TrafficLight"
	light.set_script(TrafficLightScript)
	light.position = position3
	light.rotation = Vector3(0.0, randf_range(-PI, PI), 0.0)
	parent.add_child(light)
	return light


static func _spawn_spikes(parent: Node3D, position3: Vector3, yaw: float) -> Node3D:
	var strip := Area3D.new()
	strip.name = "SpikeStrip"
	strip.set_script(SpikeScript)
	strip.position = position3
	strip.rotation = Vector3(0.0, yaw, 0.0)
	parent.add_child(strip)
	return strip
