extends RefCounted
## Fábrica de vehículos de tráfico por clase: sedán, SUV, deportivo, camión de
## carga y grúa. Cada perfil define masa, suspensión, par y velocidad objetivo;
## la geometría se construye aquí para no duplicar cinco escenas casi iguales.

const TrafficScript := preload("res://scripts/traffic/traffic_vehicle.gd")
const HealthScript := preload("res://scripts/combat/vehicle_health.gd")
const TowHookScript := preload("res://scripts/vehicle/tow_hook.gd")

const PROFILES := {
	"sedan": {
		"name": "TrafficSedan", "mass": 1350.0, "size": Vector3(1.8, 0.5, 4.0),
		"cabin": Vector3(1.5, 0.5, 2.0), "cabin_y": 0.45, "cabin_z": 0.15,
		"body_size": Vector3(1.8, 1.05, 4.0), "body_y": 0.1, "com_y": 0.15,
		"wheel_radius": 0.33, "wheel_y": -0.3, "track": 0.775, "axle": 1.3,
		"rest": 0.3, "travel": 0.25, "stiffness": 28.0, "max_force": 18000.0,
		"compression": 0.22, "relaxation": 0.3, "grip": 1.1,
		"engine": 0.55, "engine_max": 7000.0, "brake": 5000.0, "speed": 14.0,
		"color": Color(0.18, 0.22, 0.28), "tow": false,
	},
	"suv": {
		"name": "TrafficSUV", "mass": 2200.0, "size": Vector3(2.0, 0.62, 4.6),
		"cabin": Vector3(1.78, 0.72, 2.7), "cabin_y": 0.58, "cabin_z": 0.2,
		"body_size": Vector3(2.0, 1.35, 4.6), "body_y": 0.3, "com_y": 0.3,
		"wheel_radius": 0.4, "wheel_y": -0.34, "track": 0.86, "axle": 1.5,
		"rest": 0.34, "travel": 0.32, "stiffness": 30.0, "max_force": 26000.0,
		"compression": 0.26, "relaxation": 0.36, "grip": 1.05,
		"engine": 0.5, "engine_max": 9500.0, "brake": 6500.0, "speed": 15.0,
		"color": Color(0.16, 0.25, 0.18), "tow": false,
	},
	"sports": {
		"name": "TrafficSports", "mass": 1250.0, "size": Vector3(1.86, 0.44, 4.2),
		"cabin": Vector3(1.45, 0.38, 1.85), "cabin_y": 0.4, "cabin_z": 0.35,
		"body_size": Vector3(1.86, 0.98, 4.2), "body_y": 0.08, "com_y": 0.1,
		"wheel_radius": 0.34, "wheel_y": -0.3, "track": 0.82, "axle": 1.38,
		"rest": 0.3, "travel": 0.2, "stiffness": 34.0, "max_force": 21000.0,
		"compression": 0.24, "relaxation": 0.28, "grip": 1.22,
		"engine": 0.8, "engine_max": 10500.0, "brake": 6800.0, "speed": 19.0,
		"color": Color(0.55, 0.09, 0.08), "tow": false,
	},
	"truck": {
		"name": "TrafficTruck", "mass": 4200.0, "size": Vector3(2.3, 1.0, 6.4),
		"cabin": Vector3(2.2, 1.5, 2.2), "cabin_y": 1.0, "cabin_z": -1.8,
		"body_size": Vector3(2.3, 2.1, 6.4), "body_y": 0.7, "com_y": 0.55,
		"wheel_radius": 0.5, "wheel_y": -0.45, "track": 0.95, "axle": 2.2,
		"rest": 0.4, "travel": 0.32, "stiffness": 42.0, "max_force": 62000.0,
		"compression": 0.34, "relaxation": 0.44, "grip": 1.12,
		"engine": 0.45, "engine_max": 14500.0, "brake": 9200.0, "speed": 11.0,
		"color": Color(0.42, 0.3, 0.15), "tow": false,
	},
	"tow": {
		"name": "TowTruck", "mass": 4500.0, "size": Vector3(2.3, 1.0, 6.0),
		"cabin": Vector3(2.2, 1.5, 2.2), "cabin_y": 1.0, "cabin_z": -1.6,
		"body_size": Vector3(2.3, 2.1, 6.0), "body_y": 0.7, "com_y": 0.6,
		"wheel_radius": 0.5, "wheel_y": -0.45, "track": 0.95, "axle": 2.1,
		"rest": 0.4, "travel": 0.32, "stiffness": 44.0, "max_force": 64000.0,
		"compression": 0.34, "relaxation": 0.44, "grip": 1.14,
		"engine": 0.5, "engine_max": 15500.0, "brake": 9600.0, "speed": 12.0,
		"color": Color(0.8, 0.62, 0.1), "tow": true,
	},
}


static func profile_names() -> Array:
	return PROFILES.keys()


static func create(kind: String) -> VehicleBody3D:
	var key := kind if PROFILES.has(kind) else "sedan"
	var profile: Dictionary = PROFILES[key]
	var body := VehicleBody3D.new()
	body.set_script(TrafficScript)
	body.name = profile["name"]
	# Capa 1 (mundo) + capa 2 (vehículos): el pulso, hidrantes y semáforos
	# consultan la capa 2, y los vehículos siguen chocando entre sí.
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = profile["mass"]
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = 0.02
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = 0.6
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0.0, profile["com_y"], 0.02)
	body.set("vehicle_class", key)
	body.set("engine_factor", profile["engine"])
	body.set("max_engine_force", profile["engine_max"])
	body.set("max_brake_force", profile["brake"])
	body.set("ai_target_speed", profile["speed"])

	var material := StandardMaterial3D.new()
	material.albedo_color = profile["color"]
	material.metallic = 0.55
	material.roughness = 0.4
	_add_mesh(body, "Chassis", profile["size"], Vector3(0, -0.05, 0), material)
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.04, 0.06, 0.08)
	glass.metallic = 0.35
	glass.roughness = 0.15
	_add_mesh(body, "Cabin", profile["cabin"],
		Vector3(0, profile["cabin_y"], profile["cabin_z"]), glass)
	_add_collision(body, profile["body_size"],
		Vector3(0, profile["body_y"], 0))
	_add_wheels(body, profile)
	_add_sensors(body, profile)
	var health := Node3D.new()
	health.name = "VehicleHealth"
	health.set_script(HealthScript)
	body.add_child(health)
	# El conductor civil reacciona si le roban el coche (huye o baja a pelear).
	var theft := Node.new()
	theft.name = "TheftReaction"
	theft.set_script(load("res://scripts/vehicle/theft_reaction.gd"))
	body.add_child(theft)
	if profile["tow"]:
		var hook := Node.new()
		hook.name = "TowHook"
		hook.set_script(TowHookScript)
		body.add_child(hook)
	return body


static func _add_mesh(parent: Node3D, node_name: String, size: Vector3,
		position3: Vector3, material: Material) -> void:
	var mesh := BoxMesh.new()
	mesh.size = size
	mesh.material = material
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = position3
	parent.add_child(instance)


static func _add_collision(parent: Node3D, size: Vector3, position3: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = shape
	collision.position = position3
	parent.add_child(collision)


static func _add_wheels(body: VehicleBody3D, profile: Dictionary) -> void:
	var tire_material := StandardMaterial3D.new()
	tire_material.albedo_color = Color(0.035, 0.035, 0.04)
	tire_material.roughness = 0.92
	var specs: Array = [
		["WheelFrontLeft", -1.0, -1.0, true, false],
		["WheelFrontRight", 1.0, -1.0, true, false],
		["WheelRearLeft", -1.0, 1.0, false, true],
		["WheelRearRight", 1.0, 1.0, false, true],
	]
	for spec in specs:
		var radius: float = profile["wheel_radius"]
		var wheel := VehicleWheel3D.new()
		wheel.name = spec[0]
		wheel.position = Vector3(profile["track"] * spec[1], profile["wheel_y"],
			profile["axle"] * spec[2])
		wheel.wheel_radius = radius
		wheel.wheel_rest_length = profile["rest"]
		wheel.suspension_travel = profile["travel"]
		wheel.suspension_stiffness = profile["stiffness"]
		wheel.suspension_max_force = profile["max_force"]
		wheel.damping_compression = profile["compression"]
		wheel.damping_relaxation = profile["relaxation"]
		wheel.wheel_friction_slip = profile["grip"] \
			if spec[4] else profile["grip"] * 0.95
		wheel.use_as_steering = spec[3]
		wheel.use_as_traction = spec[4]
		body.add_child(wheel)
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = radius
		cylinder.bottom_radius = radius
		cylinder.height = radius * 0.78
		cylinder.radial_segments = 20
		cylinder.material = tire_material
		var tire := MeshInstance3D.new()
		tire.name = "Tire"
		tire.mesh = cylinder
		tire.position = Vector3(0, -float(profile["rest"]), 0)
		tire.rotation = Vector3(0, 0, PI * 0.5)
		wheel.add_child(tire)


static func _add_sensors(body: VehicleBody3D, profile: Dictionary) -> void:
	var front: float = -float(profile["size"].z) * 0.5 - 0.2
	for spec in [["SensorCenter", 0.0], ["SensorLeft", -1.0], ["SensorRight", 1.0]]:
		var sensor := RayCast3D.new()
		sensor.name = spec[0]
		sensor.position = Vector3(spec[1], 0.4, front)
		sensor.rotation = Vector3(0.0, spec[1] * -0.15, 0.0)
		sensor.collision_mask = 5
		sensor.enabled = false
		body.add_child(sensor)
