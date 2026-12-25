extends RefCounted
## Fábrica de vehículos de tráfico por clase: sedán, SUV, deportivo, camión de
## carga y grúa. Cada perfil define masa, suspensión, par y velocidad objetivo;
## la geometría se construye aquí para no duplicar cinco escenas casi iguales.

const TrafficScript := preload("res://scripts/traffic/traffic_vehicle.gd")
const HealthScript := preload("res://scripts/combat/vehicle_health.gd")
const TowHookScript := preload("res://scripts/vehicle/tow_hook.gd")
const TheftScript := preload("res://scripts/vehicle/theft_reaction.gd")
const VehicleBodyBuilder := preload("res://scripts/vehicle/vehicle_body_builder.gd")
const VehicleProfiles := preload("res://scripts/vehicle/vehicle_profiles.gd")
const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")

# compression/relaxation son fracciones del amortiguamiento crítico (2·√stiffness).
const PROFILES := {
	"sedan": {
		"name": "TrafficSedan", "mass": 1350.0, "size": Vector3(1.8, 0.5, 4.0),
		"cabin": Vector3(1.5, 0.5, 2.0), "cabin_y": 0.45, "cabin_z": 0.15,
		"body_size": Vector3(1.8, 1.05, 4.0), "body_y": 0.1, "com_y": 0.15,
		"wheel_radius": 0.33, "wheel_y": -0.3, "track": 0.775, "axle": 1.3,
		"rest": 0.3, "travel": 0.25, "stiffness": 28.0, "max_force": 18000.0,
		"compression": 0.3, "relaxation": 0.5, "grip": 1.1,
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
		"body_size": Vector3(2.3, 2.1, 6.4), "body_y": 0.7, "com_y": 0.2,
		"wheel_radius": 0.5, "wheel_y": -0.45, "track": 0.95, "axle": 2.2,
		"rest": 0.4, "travel": 0.32, "stiffness": 42.0, "max_force": 62000.0,
		"compression": 0.34, "relaxation": 0.44, "grip": 1.12,
		"engine": 0.45, "engine_max": 14500.0, "brake": 9200.0, "speed": 11.0,
		"color": Color(0.42, 0.3, 0.15), "tow": false,
	},
	"tow": {
		"name": "TowTruck", "mass": 4500.0, "size": Vector3(2.3, 1.0, 6.0),
		"cabin": Vector3(2.2, 1.5, 2.2), "cabin_y": 1.0, "cabin_z": -1.6,
		"body_size": Vector3(2.3, 2.1, 6.0), "body_y": 0.7, "com_y": 0.2,
		"wheel_radius": 0.5, "wheel_y": -0.45, "track": 0.95, "axle": 2.1,
		"rest": 0.4, "travel": 0.32, "stiffness": 44.0, "max_force": 64000.0,
		"compression": 0.34, "relaxation": 0.44, "grip": 1.14,
		"engine": 0.5, "engine_max": 15500.0, "brake": 9600.0, "speed": 12.0,
		"color": Color(0.8, 0.62, 0.1), "tow": true,
	},
}

# Radio -> [nombre, malla, transformación] de cada pieza visual de la rueda.
static var _wheel_parts := {}


static func profile_names() -> Array:
	return PROFILES.keys()


static func create(kind: String, finish: float = 1.0) -> VehicleBody3D:
	var key := kind
	if not PROFILES.has(key):
		var resolved := VehicleCatalog.resolve(key)
		key = resolved if not resolved.is_empty() else "sedan"
	var profile := _profile_for(key, finish)
	var body := VehicleBody3D.new()
	body.set_script(TrafficScript)
	body.name = profile["name"]
	_setup_body(body, key, profile)

	VehicleBodyBuilder.build(body, profile)
	_add_collision(body, profile["body_size"],
		Vector3(0, profile["body_y"], 0))
	_add_wheels(body, profile)
	_add_sensors(body, profile)
	_add_components(body, profile)
	VehicleProfiles.apply_drivetrain(body, key)
	body.tree_entered.connect(func() -> void: PhysicsBubble.install(body.get_tree()), CONNECT_ONE_SHOT)
	if profile.has("tier"):
		body.set_meta("tier", profile["tier"])
		body.set_meta("price", profile["price"])
		body.set_meta("palette", profile["palette"])
	return body


static func _setup_body(body: VehicleBody3D, key: String, profile: Dictionary) -> void:
	# Capa 1 (mundo) + capa 2 (vehículos): el pulso, hidrantes y semáforos
	# consultan la capa 2, y los vehículos siguen chocando entre sí.
	body.collision_layer = 3
	body.collision_mask = 3
	body.mass = profile["mass"]
	body.linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.linear_damp = float(profile.get("linear_damp", 0.02))
	body.angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	body.angular_damp = 0.6
	body.center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	body.center_of_mass = Vector3(0.0, profile["com_y"],
		float(profile.get("com_z", 0.02)))
	body.set("vehicle_class", key)
	body.set("engine_factor", profile["engine"])
	body.set("max_engine_force", profile["engine_max"])
	body.set("max_brake_force", profile["brake"])
	body.set("ai_target_speed", profile["speed"])
	body.set("wheel_radius", profile["wheel_radius"])
	body.set("wheelbase", float(profile["axle"]) * 2.0)
	body.set("track_width", float(profile["track"]) * 2.0)


static func _add_components(body: VehicleBody3D, profile: Dictionary) -> void:
	var health := Node3D.new()
	health.name = "VehicleHealth"
	health.set_script(HealthScript)
	var durability := 100.0 * float(profile.get("durability", 1.0))
	health.set("max_health", durability)
	health.set("health", durability)
	body.add_child(health)
	# El conductor civil reacciona si le roban el coche (huye o baja a pelear).
	var theft := Node.new()
	theft.name = "TheftReaction"
	theft.set_script(TheftScript)
	body.add_child(theft)
	if profile["tow"]:
		var hook := Node.new()
		hook.name = "TowHook"
		hook.set_script(TowHookScript)
		body.add_child(hook)


## Perfil de fábrica heredado o derivado del catálogo paramétrico.
static func _profile_for(key: String, finish: float = 1.0) -> Dictionary:
	if PROFILES.has(key):
		return PROFILES[key]
	var model := VehicleCatalog.model(key)
	if model.is_empty():
		return PROFILES["sedan"]
	return _from_catalog(key, model, finish)


## Traduce los campos del catálogo a la geometría y física de la fábrica.
static func _from_catalog(key: String, model: Dictionary, finish: float = 1.0) -> Dictionary:
	var mass: float = model["masa_kg"]
	var width: float = model["ancho_m"]
	var height: float = model["alto_m"]
	var length: float = model["largo_m"]
	var wheelbase: float = model["batalla_m"]
	var radius: float = model["radio_rueda_m"]
	var damping: Dictionary = model["amortiguacion"]
	var half_base := wheelbase * 0.5
	return {
		"name": String(model["label"]), "mass": mass,
		"size": Vector3(width, height * 0.35, length),
		"cabin": Vector3(width * 0.86, height * 0.34, length * 0.46),
		"cabin_y": height * 0.31, "cabin_z": 0.15,
		"body_size": Vector3(width, height * 0.72, length), "body_y": 0.1,
		"com_y": height * 0.11,
		"com_z": (0.5 - float(model["reparto_peso_delantero"])) * half_base,
		"wheel_radius": radius, "wheel_y": -radius * 0.9,
		"track": float(model["via_m"]) * 0.5, "axle": half_base,
		"rest": radius * 0.9, "travel": radius * 0.75,
		"stiffness": clampf(float(model["rigidez_suspension"]) * 0.7, 24.0, 52.0),
		"max_force": clampf(mass * 13.0, 12000.0, 65000.0),
		"compression": float(damping["compression"]), "relaxation": float(damping["relaxation"]),
		"grip": float(model["agarre_lateral"]), "engine": 0.55,
		"engine_max": clampf(float(model["par_max_nm"]) * 20.0, 6000.0, 18000.0),
		"brake": float(model["frenada_max"]),
		"speed": clampf(float(model["velocidad_max_kmh"]) / 3.6 * 0.38, 8.0, 14.0),
		"color": model["color_principal"], "tow": false,
		"finish": clampf(finish, 0.35, 1.0),
		"linear_damp": 0.01 + float(model["drag_cd"]) * 0.06,
		"durability": float(model["durabilidad_motor"]),
		"tier": String(model["tier_economico"]),
		"price": float(model["precio_estimado"]),
		"palette": model["paleta_colores"],
	}


static func _add_collision(parent: Node3D, size: Vector3, position3: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collision := CollisionShape3D.new()
	collision.name = "CollisionShape3D"
	collision.shape = shape
	collision.position = position3
	parent.add_child(collision)


static func _add_wheels(body: VehicleBody3D, profile: Dictionary) -> void:
	# Las clases con tracción total mueven también el eje delantero.
	var front_drive: bool = VehicleProfiles.wheels_drive(
		body, str(body.get("vehicle_class")))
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
		wheel.damping_compression = profile["compression"] * 2.0 * sqrt(profile["stiffness"])
		wheel.damping_relaxation = profile["relaxation"] * 2.0 * sqrt(profile["stiffness"])
		wheel.wheel_friction_slip = profile["grip"] \
			if spec[4] else profile["grip"] * 0.95
		wheel.use_as_steering = spec[3]
		wheel.use_as_traction = spec[4] or (spec[3] and front_drive)
		body.add_child(wheel)
		_add_tire(wheel, radius)


## La rueda visual solo depende del radio: se monta una vez por medida y las
## demás comparten mallas y materiales (montarla costaba ~0,4 ms por rueda).
static func _add_tire(wheel: VehicleWheel3D, radius: float) -> void:
	if _wheel_parts.has(radius):
		for part: Array in _wheel_parts[radius]:
			var copy := MeshInstance3D.new()
			copy.name = part[0]
			copy.mesh = part[1]
			copy.transform = part[2]
			wheel.add_child(copy)
		return
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.035, 0.035, 0.04)
	material.roughness = 0.92
	var cylinder := CylinderMesh.new()
	cylinder.top_radius = radius
	cylinder.bottom_radius = radius
	cylinder.height = radius * 0.95
	cylinder.radial_segments = 24
	cylinder.material = material
	var tire := MeshInstance3D.new()
	tire.name = "Tire"
	tire.mesh = cylinder
	tire.position = Vector3.ZERO
	tire.rotation = Vector3(0, 0, PI * 0.5)
	wheel.add_child(tire)
	VehicleBodyBuilder.build_wheel(wheel, radius)
	_wheel_parts[radius] = wheel.get_children().map(
		func(node: MeshInstance3D) -> Array: return [node.name, node.mesh, node.transform])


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
