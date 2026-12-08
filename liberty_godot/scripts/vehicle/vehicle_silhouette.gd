extends RefCounted
## Silueta y pintura por modelo: ajusta la cabina de los perfiles del catálogo
## sin tocar la huella del chasis, añade piezas distintivas que se funden en
## BodyShell (sin draw calls extra) y comparte una única pintura PBR ligera con
## Fresnel en los bordes. Es RefCounted puro: no crea autoloads ni nodos
## persistentes; solo MeshKit y primitivas al decorar.

const MeshKit := preload("res://scripts/vehicle/vehicle_mesh_kit.gd")

## Mismo centro de volumen que usa vehicle_body_builder para el chasis.
const BODY_CENTER_Y := -0.05
## Solape mínimo para que la cabina siga apoyada sobre la chapa.
const CABIN_SEAT := 0.002

## Respuesta metálica de la pintura, alineada con vehicle_body_builder.
const CLASS_METALLIC := {
	"sedan": 0.5, "suv": 0.55, "sports": 0.78, "truck": 0.32, "tow": 0.4,
	"aston_gt": 0.82, "ls400": 0.55, "corolla": 0.5, "hatch_econ": 0.45,
	"suv_family": 0.55, "van_cargo": 0.32, "super_exotic": 0.9,
}

## Ajustes de cabina por modelo: escala (ancho, alto, largo) y centro de la
## cabina como fracción del largo (positivo = hacia atrás). Solo se tocan
## cabina y techo; size y body_size quedan intactos para respetar la colisión.
const SHAPES := {
	# Fastback bajo y ancho: techo bajo, cabina corta retrasada y morro largo.
	"aston_gt": {"scale": Vector3(1.03, 0.76, 0.87), "z": 0.07},
	# Berlina de tres volúmenes: cabina amplia, centrada y maletero horizontal.
	"ls400": {"scale": Vector3(1.0, 1.02, 1.02), "z": 0.02},
	# Sedán compacto de proporciones limpias, casi el perfil genérico.
	"corolla": {"scale": Vector3(1.0, 1.0, 1.0), "z": 0.025},
	# Compacto de trasera corta y cabina alta que llega casi al portón.
	"hatch_econ": {"scale": Vector3(1.0, 1.10, 1.16), "z": 0.068},
	# Familiar alto con cabina erguida y algo más de volumen acristalado.
	"suv_family": {"scale": Vector3(1.0, 1.15, 1.06), "z": 0.051},
	# Furgoneta: volumen alto y largo con cabina adelantada sobre el eje.
	"van_cargo": {"scale": Vector3(1.02, 1.24, 1.16), "z": -0.122},
	# Exótico: muy bajo y ancho, cabina en cuña adelantada y techo mínimo.
	"super_exotic": {"scale": Vector3(1.05, 0.74, 0.86), "z": -0.03},
}

## Un solo shader espacial para todas las carrocerías. El Fresnel sube el brillo
## del borde y la micro-rugosidad se concentra en los ángulos rasantes.
const SHADER_CODE := """shader_type spatial;

uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.5;
uniform float roughness_amount : hint_range(0.0, 1.0) = 0.3;
uniform float fresnel_amount : hint_range(0.0, 1.0) = 0.4;
uniform float micro_roughness : hint_range(0.0, 1.0) = 0.1;

void fragment() {
	float facing = clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0);
	float rim = pow(1.0 - facing, 4.0);
	ALBEDO = albedo_color.rgb;
	METALLIC = metallic_amount;
	ROUGHNESS = clamp(roughness_amount + micro_roughness * rim, 0.02, 1.0);
	SPECULAR = 0.5;
	EMISSION = albedo_color.rgb * rim * fresnel_amount * 0.12;
}
"""

static var _shader: Shader = null
static var _paint_cache: Dictionary = {}


## Copia ajustada del perfil para el modelo. Los ids heredados o desconocidos
## (sedan, suv, sports, truck, tow...) y los alias se devuelven sin cambios.
static func shape(profile: Dictionary, model: String) -> Dictionary:
	var shaped: Dictionary = profile.duplicate(true)
	if not SHAPES.has(model) or not shaped.has("cabin") or not shaped.has("size"):
		return shaped
	var spec: Dictionary = SHAPES[model]
	var scale: Vector3 = spec["scale"]
	var cabin: Vector3 = shaped["cabin"]
	cabin = Vector3(cabin.x * scale.x, cabin.y * scale.y, cabin.z * scale.z)
	var size: Vector3 = shaped["size"]
	shaped["cabin"] = cabin
	shaped["cabin_z"] = size.z * float(spec["z"])
	# La base de la cabina sigue sobre la chapa; el techo sube o baja según el
	# alto de cabina, de modo que nunca se separa del volumen de la carrocería.
	shaped["cabin_y"] = BODY_CENTER_Y + size.y * 0.5 + cabin.y * 0.5 + CABIN_SEAT
	return shaped


## Añade piezas distintivas con los materiales ya existentes. Debe llamarse
## después de esculpir la carrocería y ANTES de MeshKit.merge_all para que todo
## acabe en BodyShell sin draw calls adicionales. El perfil recibido debe ser el
## mismo que se usó al construir (ya pasado por shape) para que las piezas
## encajen con la cabina ajustada.
static func decorate(body: VehicleBody3D, profile: Dictionary, model: String,
		mats: Dictionary) -> void:
	if body == null or profile.is_empty() or not mats.has("paint"):
		return
	for key in ["trim", "chrome", "glass"]:
		if not mats.has(key):
			return
	match model:
		"aston_gt": _decor_aston(body, profile, mats)
		"ls400": _decor_ls400(body, profile, mats)
		"corolla": _decor_corolla(body, profile, mats)
		"hatch_econ": _decor_hatch(body, profile, mats)
		"suv_family": _decor_suv(body, profile, mats)
		"van_cargo": _decor_van(body, profile, mats)
		"super_exotic": _decor_exotic(body, profile, mats)


## Pintura automotriz compartida: un único Shader y caché por color/finish/
## metálico. Con finish=1.0 queda un barniz limpio; con 0.55-0.62, más mate.
static func paint(profile: Dictionary, model: String) -> ShaderMaterial:
	var finish := clampf(float(profile.get("finish", 1.0)), 0.35, 1.0)
	var wear := 1.0 - finish
	var metallic := float(CLASS_METALLIC.get(model, 0.5)) * lerpf(0.65, 1.0, finish)
	var base: Color = profile.get("color", Color(0.5, 0.5, 0.5))
	base = base.darkened(0.12 * wear)
	var key := "%s|%.3f|%.3f" % [base.to_html(false), finish, metallic]
	if _paint_cache.has(key):
		return _paint_cache[key] as ShaderMaterial
	var material := ShaderMaterial.new()
	material.shader = _shared_shader()
	material.set_shader_parameter("albedo_color", base)
	material.set_shader_parameter("metallic_amount", metallic)
	material.set_shader_parameter("roughness_amount", lerpf(0.28, 0.62, wear))
	material.set_shader_parameter("micro_roughness", 0.04 + wear * 0.4)
	material.set_shader_parameter("fresnel_amount", lerpf(0.42, 0.18, wear))
	_paint_cache[key] = material
	return material


static func _shared_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
	return _shader


## Medidas derivadas del perfil para colocar las piezas en espacio del cuerpo.
static func _bounds(profile: Dictionary) -> Dictionary:
	var size: Vector3 = profile["size"]
	var cabin: Vector3 = profile["cabin"]
	var cabin_y: float = float(profile["cabin_y"])
	return {
		"size": size, "width": size.x, "height": size.y, "length": size.z,
		"cabin": cabin, "cabin_y": cabin_y, "cabin_z": float(profile["cabin_z"]),
		"top": BODY_CENTER_Y + size.y * 0.5,
		"bottom": BODY_CENTER_Y - size.y * 0.5,
		"front": -size.z * 0.5, "rear": size.z * 0.5,
		"roof": cabin_y + cabin.y * 0.5,
	}


## Splitter, difusor con aletas y rejillas de capó: perfil agresivo de GT.
static func _decor_aston(body: Node3D, profile: Dictionary, mats: Dictionary) -> void:
	var g := _bounds(profile)
	var width: float = g["width"]
	var height: float = g["height"]
	var cabin: Vector3 = g["cabin"]
	var vent_z: float = float(g["cabin_z"]) - cabin.z * 0.5 - 0.28
	MeshKit.box(body, "SilhouetteSplitter",
		Vector3(0.0, float(g["bottom"]) + 0.035, float(g["front"]) - 0.07),
		Vector3(width * 0.96, 0.045, 0.18), mats["trim"])
	MeshKit.box(body, "SilhouetteDiffuser",
		Vector3(0.0, float(g["bottom"]) + 0.055, float(g["rear"]) + 0.06),
		Vector3(width * 0.84, 0.06, 0.2), mats["trim"])
	for side in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		MeshKit.box(body, "SilhouetteDiffuserFin" + suffix,
			Vector3(width * 0.22 * side, float(g["bottom"]) + 0.035,
				float(g["rear"]) + 0.06),
			Vector3(0.03, 0.1, 0.18), mats["chrome"])
		MeshKit.box(body, "SilhouetteHoodVent" + suffix,
			Vector3(width * 0.26 * side, float(g["top"]) - height * 0.01, vent_z),
			Vector3(0.16, 0.018, 0.3), mats["trim"])


## Cintura cromada, pilar C ancho y galón de maletero: berlina ejecutiva.
static func _decor_ls400(body: Node3D, profile: Dictionary, mats: Dictionary) -> void:
	var g := _bounds(profile)
	var width: float = g["width"]
	var length: float = g["length"]
	var cabin: Vector3 = g["cabin"]
	var cabin_y: float = g["cabin_y"]
	var cabin_z: float = g["cabin_z"]
	for side in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		MeshKit.box(body, "SilhouetteBelt" + suffix,
			Vector3((width * 0.5 + 0.022) * side,
				float(g["top"]) - float(g["height"]) * 0.27, 0.0),
			Vector3(0.022, 0.028, length * 0.6), mats["chrome"])
		MeshKit.box(body, "SilhouettePillarC" + suffix,
			Vector3(cabin.x * 0.455 * side, cabin_y, cabin_z + cabin.z * 0.32),
			Vector3(0.07, cabin.y * 0.9, cabin.z * 0.24), mats["paint"])
	MeshKit.box(body, "SilhouetteTrunkGarnish",
		Vector3(0.0, float(g["top"]) - float(g["height"]) * 0.03,
			float(g["rear"]) + 0.02),
		Vector3(width * 0.55, 0.025, 0.035), mats["chrome"])


## Detalles sobrios: cintura de ventanillas, labio delantero y galón trasero.
static func _decor_corolla(body: Node3D, profile: Dictionary, mats: Dictionary) -> void:
	var g := _bounds(profile)
	var width: float = g["width"]
	var cabin: Vector3 = g["cabin"]
	var cabin_y: float = g["cabin_y"]
	var cabin_z: float = g["cabin_z"]
	for side in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		MeshKit.box(body, "SilhouetteWindowTrim" + suffix,
			Vector3(cabin.x * 0.485 * side, cabin_y + cabin.y * 0.18, cabin_z),
			Vector3(0.014, 0.02, cabin.z * 0.72), mats["chrome"])
	MeshKit.box(body, "SilhouetteFrontLip",
		Vector3(0.0, float(g["bottom"]) + 0.04, float(g["front"]) - 0.04),
		Vector3(width * 0.62, 0.04, 0.1), mats["trim"])
	MeshKit.box(body, "SilhouetteTrunkTrim",
		Vector3(0.0, float(g["top"]) - float(g["height"]) * 0.03,
			float(g["rear"]) + 0.015),
		Vector3(width * 0.42, 0.018, 0.03), mats["chrome"])


## Portón acristalado y alerón de techo bajo: trasera corta de hatchback.
static func _decor_hatch(body: Node3D, profile: Dictionary, mats: Dictionary) -> void:
	var g := _bounds(profile)
	var width: float = g["width"]
	var height: float = g["height"]
	var cabin: Vector3 = g["cabin"]
	MeshKit.box(body, "SilhouetteHatchGlass",
		Vector3(0.0, float(g["top"]) - height * 0.08, float(g["rear"]) + 0.035),
		Vector3(width * 0.62, height * 0.24, 0.025), mats["glass"])
	MeshKit.box(body, "SilhouetteHatchLip",
		Vector3(0.0, float(g["roof"]) + 0.012,
			float(g["cabin_z"]) + cabin.z * 0.43),
		Vector3(cabin.x * 0.86, 0.03, 0.16), mats["trim"])


## Barras de techo y placas de protección: familiar alto y robusto.
static func _decor_suv(body: Node3D, profile: Dictionary, mats: Dictionary) -> void:
	var g := _bounds(profile)
	var width: float = g["width"]
	var height: float = g["height"]
	var cabin: Vector3 = g["cabin"]
	var cabin_z: float = g["cabin_z"]
	for side in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		MeshKit.box(body, "SilhouetteRoofRail" + suffix,
			Vector3(cabin.x * 0.38 * side, float(g["roof"]) + 0.035, cabin_z),
			Vector3(0.05, 0.04, cabin.z * 0.68), mats["trim"])
	MeshKit.box(body, "SilhouetteSkidFront",
		Vector3(0.0, float(g["bottom"]) + 0.05, float(g["front"]) - 0.05),
		Vector3(width * 0.6, height * 0.06, 0.12), mats["chrome"])
	MeshKit.box(body, "SilhouetteSkidRear",
		Vector3(0.0, float(g["bottom"]) + 0.05, float(g["rear"]) + 0.05),
		Vector3(width * 0.6, height * 0.06, 0.12), mats["chrome"])


## Lunas de carga laterales y traseras, más la junta central de puertas.
static func _decor_van(body: Node3D, profile: Dictionary, mats: Dictionary) -> void:
	var g := _bounds(profile)
	var width: float = g["width"]
	var height: float = g["height"]
	var length: float = g["length"]
	var glass_y: float = float(g["top"]) - height * 0.1
	for side in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		MeshKit.box(body, "SilhouetteCargoDoorGlass" + suffix,
			Vector3(width * 0.22 * side, glass_y, float(g["rear"]) + 0.035),
			Vector3(width * 0.3, height * 0.16, 0.022), mats["glass"])
		MeshKit.box(body, "SilhouetteCargoSideGlass" + suffix,
			Vector3((width * 0.5 + 0.012) * side, glass_y,
				float(g["rear"]) - length * 0.14),
			Vector3(0.014, height * 0.14, length * 0.13), mats["glass"])
	MeshKit.box(body, "SilhouetteDoorSplit",
		Vector3(0.0, glass_y, float(g["rear"]) + 0.04),
		Vector3(0.02, height * 0.28, 0.03), mats["chrome"])


## Splitter, difusor y placas del alerón: cuña muy baja de superdeportivo.
static func _decor_exotic(body: Node3D, profile: Dictionary, mats: Dictionary) -> void:
	var g := _bounds(profile)
	var width: float = g["width"]
	var height: float = g["height"]
	MeshKit.box(body, "SilhouetteSplitter",
		Vector3(0.0, float(g["bottom"]) + 0.03, float(g["front"]) - 0.09),
		Vector3(width, 0.035, 0.2), mats["trim"])
	MeshKit.box(body, "SilhouetteDiffuser",
		Vector3(0.0, float(g["bottom"]) + 0.05, float(g["rear"]) + 0.05),
		Vector3(width * 0.86, 0.05, 0.18), mats["trim"])
	for side in [-1.0, 1.0]:
		var suffix := "Right" if side > 0.0 else "Left"
		MeshKit.box(body, "SilhouetteWingEnd" + suffix,
			Vector3(width * 0.41 * side, float(g["top"]) + height * 0.16,
				float(g["rear"]) - 0.28),
			Vector3(0.02, 0.13, 0.24), mats["trim"])
		MeshKit.box(body, "SilhouetteDiffuserFin" + suffix,
			Vector3(width * 0.24 * side, float(g["bottom"]) + 0.03,
				float(g["rear"]) + 0.05),
			Vector3(0.03, 0.08, 0.16), mats["trim"])
