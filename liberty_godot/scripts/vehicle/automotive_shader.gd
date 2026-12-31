extends RefCounted
## Pintura automotriz PBR compartida por todo el tráfico de catálogo.
## Un único Shader (una sola compilación y ningún pase extra) y una caché de
## ShaderMaterial por color/acabado: las carrocerías iguales comparten
## material y no suben las draw calls. En un solo fragment() barato:
##  - Laca transparente (clearcoat) sobre la base metálica.
##  - Escama metálica en espacio de objeto, con intensidad acotada: aclara u
##    oscurece poco cada celda y se apaga con la distancia para no parpadear.
##  - Desgaste: el acabado del barrio (DistrictEconomy.finish_factor llega
##    como profile.finish) apaga la laca, sube la rugosidad y ensucia la chapa.
##  - Lluvia y noche (uniforms de la caché, no por coche).
## La suciedad y los arañazos de cada coche van en parámetros de instancia, que
## escribe VehicleSurfaceWearController, para no romper el material compartido.

const DEFAULT_METALLIC := 0.5
## Respuesta metálica por modelo o clase (igual que la pintura anterior).
const CLASS_METALLIC := {
	"sedan": 0.5, "suv": 0.55, "sports": 0.78, "truck": 0.32, "tow": 0.4,
	"aston_gt": 0.82, "ls400": 0.55, "corolla": 0.5, "hatch_econ": 0.45,
	"suv_family": 0.55, "van_cargo": 0.32, "super_exotic": 0.9,
	"police": 0.38, "trailer": 0.4,
}
## Densidad de la escama por modelo (0 = pintura sólida).
const CLASS_FLAKE := {
	"aston_gt": 0.9, "super_exotic": 1.0, "ls400": 0.75, "sports": 0.8,
	"corolla": 0.45, "sedan": 0.45, "hatch_econ": 0.3, "suv_family": 0.5,
	"suv": 0.5, "van_cargo": 0.15, "truck": 0.1, "tow": 0.1,
	"police": 0.33, "trailer": 0.25,
}

static var _shader: Shader = null
static var _cache: Dictionary = {}
static var _wetness := 0.0
static var _night := 0.0


## Shader compartido (se crea una vez y lo reutilizan todos los coches).
static func shader() -> Shader:
	if _shader == null:
		_shader = load(AutomotivePbrMaterialSolver.SHADER_PATH)
	return _shader


## Pintura cacheada para el perfil y el modelo. finish (0,35..1) viene del
## barrio: 1 recién encerado, 0,35 castigado por el sol y la calle.
static func paint(profile: Dictionary, model: String) -> ShaderMaterial:
	var finish := clampf(float(profile.get("finish", 1.0)), 0.35, 1.0)
	var wear := (1.0 - finish) / 0.65
	var metallic := float(CLASS_METALLIC.get(model, DEFAULT_METALLIC)) * lerpf(0.65, 1.0, finish)
	var base: Color = profile.get("color", Color(0.5, 0.5, 0.5))
	base = base.darkened(0.12 * (1.0 - finish))
	var key := "%s|%.3f|%.3f|%s" % [base.to_html(false), finish, metallic, model]
	if _cache.has(key):
		return _cache[key] as ShaderMaterial
	var material := AutomotivePbrMaterialSolver.build_clearcoat_material(base, _preset(model))
	var flake := float(CLASS_FLAKE.get(model, 0.4)) * AutomotivePbrMaterialSolver.MAX_SAFE_FLAKE_STRENGTH
	material.set_shader_parameter("u_metallic", metallic)
	material.set_shader_parameter("u_flake_strength", flake)
	_age(material, "u_roughness", 0.6, wear)
	_age(material, "u_clearcoat", 0.25, wear)
	_age(material, "u_clearcoat_roughness", 0.34, wear)
	material.set_shader_parameter("wear", wear)
	material.set_shader_parameter("wetness", _wetness)
	material.set_shader_parameter("night", _night)
	_cache[key] = material
	return material


static func _preset(model: String) -> int:
	match model:
		"truck", "van_cargo", "tow":
			return AutomotivePbrMaterialSolver.FinishPreset.WORK_FLEET
		"sports", "aston_gt", "super_exotic", "ls400":
			return AutomotivePbrMaterialSolver.FinishPreset.METALLIC_SHOWROOM
		"police":
			return AutomotivePbrMaterialSolver.FinishPreset.POLICE_PATROL
	return AutomotivePbrMaterialSolver.FinishPreset.GLOSS_FACTORY


## Lleva un parámetro del acabado de fábrica hacia su valor de coche castigado.
static func _age(material: ShaderMaterial, param: String, worn: float, wear: float) -> void:
	material.set_shader_parameter(param, lerpf(material.get_shader_parameter(param), worn, wear))


## Lluvia (0..1) y noche (0..1) para todas las pinturas de la caché. Solo
## escribe si cambian, WetLook ya agrupa los pasos pequeños del reloj.
static func set_environment(wetness: float, night: float) -> void:
	var w := clampf(wetness, 0.0, 1.0)
	var n := clampf(night, 0.0, 1.0)
	if is_equal_approx(w, _wetness) and is_equal_approx(n, _night):
		return
	_wetness = w
	_night = n
	for key in _cache:
		var material := _cache[key] as ShaderMaterial
		material.set_shader_parameter("wetness", w)
		material.set_shader_parameter("night", n)


static func wetness() -> float:
	return _wetness


static func night() -> float:
	return _night


## Materiales distintos en caché (cuántas pinturas comparten el tráfico).
static func cache_size() -> int:
	return _cache.size()
