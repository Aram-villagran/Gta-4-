extends SceneTree
## Hornea las prendas de npc_street_clothes.gd en scripts/visual/ropa/horneado/.
## Repetir siempre que cambien los patrones, la malla o los conjuntos:
##   godot --headless --path . --script res://scripts/visual/ropa/hornear.gd

const StreetClothes := preload("res://scripts/pedestrian/npc_street_clothes.gd")
const MODELS := "res://assets/quaternius/universal_base_characters/Superhero_%s_FullBody.gltf"


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(StreetClothes.BAKED.get_base_dir())
	var uniforms: Array = [StreetClothes.PLAYER] + StreetClothes.POLICE.values()
	var failures := _bake("Male", uniforms + Array(StreetClothes.CIVIL))
	failures += _bake("Female", Array(StreetClothes.CIVIL))
	print("horneado: ", failures, " fallos")
	quit(1 if failures > 0 else 0)


func _bake(model_name: String, outfits: Array) -> int:
	var failures := 0
	var model := (load(MODELS % model_name) as PackedScene).instantiate()
	var body := StreetClothes._body_of(model.find_child("Skeleton3D", true, false) as Skeleton3D)
	for outfit: StringName in outfits:
		var pair := StreetClothes.tailor(body, outfit)
		var path: String = StreetClothes.BAKED % [body.name, outfit]
		# La piel se guarda sin material: al cargarla toma el del modelo importado.
		(pair[1] as ArrayMesh).surface_set_material(0, null)
		for part: Array in [["ropa", pair[0]], ["piel", pair[1]]]:
			if ResourceSaver.save(part[1], path % part[0], ResourceSaver.FLAG_COMPRESS) != OK:
				failures += 1
	model.free()
	return failures
