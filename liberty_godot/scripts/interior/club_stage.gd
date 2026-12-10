extends Node3D
## Escenario principal de The Triangle: plataforma, barra de pole dance,
## reflectores giratorios y tres bailarinas con el rig humanoide, que aporta
## the_triangle_cast.gd y el escenario adopta.

const STAGE_POS := Vector3(0.0, 0.0, -11.5)

var _spotlights: Array[SpotLight3D] = []
var _dancers: Array[Node3D] = []


func _ready() -> void:
	name = "Stage"
	_build_platform()
	_build_pole()
	_build_spotlights()


func _build_platform() -> void:
	var platform := MeshInstance3D.new()
	platform.name = "StagePlatform"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(12.0, 0.35, 5.0)
	mesh.material = PbrMaterials.wood()
	platform.mesh = mesh
	platform.position = STAGE_POS + Vector3(0.0, 0.2, 0.0)
	add_child(platform)

	var rim := MeshInstance3D.new()
	var rim_mesh := BoxMesh.new()
	rim_mesh.size = Vector3(12.3, 0.08, 5.3)
	var rim_material := StandardMaterial3D.new()
	rim_material.emission_enabled = true
	rim_material.emission = Color(1.0, 0.2, 0.6)
	rim_material.emission_energy_multiplier = 3.0
	rim_mesh.material = rim_material
	rim.mesh = rim_mesh
	rim.position = STAGE_POS + Vector3(0.0, 0.04, 0.0)
	add_child(rim)


func _build_pole() -> void:
	var pole := MeshInstance3D.new()
	pole.name = "Pole"
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.07
	mesh.bottom_radius = 0.09
	mesh.height = 4.2
	mesh.radial_segments = 16
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.85, 0.85, 0.95)
	material.metallic = 0.95
	material.roughness = 0.08
	mesh.material = material
	pole.mesh = mesh
	pole.position = STAGE_POS + Vector3(0.0, 2.45, 0.0)
	add_child(pole)

	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.35, 0.75)
	light.light_energy = 2.2
	light.omni_range = 5.0
	light.shadow_enabled = false
	light.position = STAGE_POS + Vector3(0.0, 0.4, 0.0)
	add_child(light)


func _build_spotlights() -> void:
	var colors: Array[Color] = [
		Color(1.0, 0.25, 0.65), Color(0.3, 0.6, 1.0), Color(1.0, 0.85, 0.3)]
	for i in 3:
		var spot := SpotLight3D.new()
		spot.name = "Spotlight%d" % i
		spot.light_color = colors[i]
		spot.light_energy = 4.0
		spot.spot_range = 16.0
		spot.spot_angle = 22.0
		spot.shadow_enabled = false
		add_child(spot)
		spot.position = STAGE_POS + Vector3(-6.0 + i * 6.0, 7.5, 3.5)
		spot.rotation = Vector3(deg_to_rad(-62.0), 0.0, 0.0)
		_spotlights.append(spot)
		# Balanceo continuo del haz sobre la barra.
		var tween := spot.create_tween().set_loops()
		var base := spot.rotation
		tween.tween_property(spot, "rotation",
			base + Vector3(0.0, deg_to_rad(28.0), 0.0), 1.6)
		tween.tween_property(spot, "rotation", base, 1.6)


## Las bailarinas las crea el reparto de The Triangle con el rig humanoide.
func adopt_dancer(dancer: Node3D) -> void:
	_dancers.append(dancer)


func dancer_count() -> int:
	return _dancers.size()


func spotlight_count() -> int:
	return _spotlights.size()
