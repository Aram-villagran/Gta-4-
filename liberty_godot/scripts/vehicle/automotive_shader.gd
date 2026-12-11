extends RefCounted
## Pintura automotriz PBR compartida por todo el tráfico de catálogo.
## Un único Shader (una sola compilación y ningún pase extra) y una caché de
## ShaderMaterial por color/acabado: las carrocerías iguales comparten
## material y no suben las draw calls. En un solo fragment() barato:
##  - Fresnel de Schlick: el especular crece en ángulos rasantes como una
##    laca transparente, sin el segundo lóbulo de clearcoat.
##  - Escama metálica: un hash por celda en espacio de objeto inclina la
##    normal y sube el metal de algunas celdas; se apaga con la distancia
##    para no parpadear en la iGPU (sin texturas ni mipmaps).
##  - Desgaste: el acabado del barrio (DistrictEconomy.finish_factor llega
##    como profile.finish) apaga la laca y la escama, sube la rugosidad y
##    ensucia la parte baja de la carrocería.
##  - Lluvia y noche (uniforms globales de la caché, no por coche): la
##    lluvia abrillanta y refuerza el Fresnel; de noche el borde ya no emite
##    tono de cielo y el especular sube para recoger farolas y faros.

const DEFAULT_METALLIC := 0.5
## Respuesta metálica por modelo o clase (igual que la pintura anterior).
const CLASS_METALLIC := {
	"sedan": 0.5, "suv": 0.55, "sports": 0.78, "truck": 0.32, "tow": 0.4,
	"aston_gt": 0.82, "ls400": 0.55, "corolla": 0.5, "hatch_econ": 0.45,
	"suv_family": 0.55, "van_cargo": 0.32, "super_exotic": 0.9,
}
## Densidad de la escama por modelo (0 = pintura sólida).
const CLASS_FLAKE := {
	"aston_gt": 0.9, "super_exotic": 1.0, "ls400": 0.75, "sports": 0.8,
	"corolla": 0.45, "sedan": 0.45, "hatch_econ": 0.3, "suv_family": 0.5,
	"suv": 0.5, "van_cargo": 0.15, "truck": 0.1, "tow": 0.1,
}

const SHADER_CODE := """shader_type spatial;
render_mode specular_schlick_ggx;

uniform vec4 albedo_color : source_color = vec4(0.5, 0.5, 0.5, 1.0);
uniform float metallic_amount : hint_range(0.0, 1.0) = 0.5;
uniform float roughness_amount : hint_range(0.0, 1.0) = 0.3;
uniform float fresnel_amount : hint_range(0.0, 1.0) = 0.4;
uniform float flake_amount : hint_range(0.0, 1.0) = 0.5;
uniform float flake_density = 90.0;
uniform float wear : hint_range(0.0, 1.0) = 0.0;
uniform float wetness : hint_range(0.0, 1.0) = 0.0;
uniform float night : hint_range(0.0, 1.0) = 0.0;

varying vec3 obj_pos;
varying float flake_fade;

void vertex() {
	obj_pos = VERTEX;
	// La caída de la escama se resuelve por vértice: se evita un smoothstep por
	// píxel en toda la carrocería.
	flake_fade = 1.0 - smoothstep(5.0, 16.0, -(MODELVIEW_MATRIX * vec4(VERTEX, 1.0)).z);
}

float cell_hash(vec3 p) {
	p = fract(p * 0.1031);
	p += dot(p, p.zyx + 31.32);
	return fract((p.x + p.y) * p.z);
}

void fragment() {
	vec3 n = normalize(NORMAL);
	float inv = 1.0 - clamp(dot(n, VIEW), 0.0, 1.0);
	// Schlick sin pow(): cinco multiplicaciones y ningún lóbulo extra.
	float schlick = inv * inv * inv * inv * inv;
	float coat = 1.0 - wear * 0.75;
	// Escama: celdas de ~1 cm que se apagan entre 5 y 16 m. El hash de inclinación
	// solo se evalúa en las celdas encendidas (la mayoría están apagadas): dos
	// hashes menos por píxel sin cambiar el acabado.
	vec3 bent = n;
	float flake = 0.0;
	if (flake_amount > 0.0 && flake_fade > 0.0) {
		vec3 cell = floor(obj_pos * flake_density);
		float h = cell_hash(cell);
		flake = step(0.78, h) * flake_amount * coat * flake_fade;
		if (flake > 0.0) {
			vec3 tilt = vec3(cell_hash(cell + 17.0), cell_hash(cell + 41.0), h) - 0.5;
			bent = normalize(n + tilt * flake * 0.35);
		}
	}
	NORMAL = bent;
	// Suciedad: se acumula en los bajos (centro de la chapa en y = -0.05).
	float grime = wear * smoothstep(0.1, -0.5, obj_pos.y) * 0.6;
	vec3 base = albedo_color.rgb * (1.0 - grime * 0.35);
	ALBEDO = mix(base, base * vec3(0.86, 0.80, 0.70), grime);
	float rough = roughness_amount + grime * 0.3 - flake * 0.1;
	rough = mix(rough, rough * 0.5, wetness);
	ROUGHNESS = clamp(rough, 0.04, 1.0);
	METALLIC = clamp(metallic_amount + flake * 0.3, 0.0, 1.0);
	// Laca: F0 dieléctrico (0.5) que sube hacia 1.0 en los bordes.
	float lift = schlick * coat * (0.45 + 0.35 * wetness + 0.25 * night);
	SPECULAR = clamp(0.5 + lift, 0.0, 1.0);
	// Reflejo de cielo aproximado en el borde: fuerte de día y con lluvia,
	// casi nulo de noche para que la carrocería no brille sola.
	float rim = schlick * fresnel_amount * coat * (1.0 + 0.8 * wetness) * (1.0 - 0.8 * night);
	EMISSION = mix(albedo_color.rgb, vec3(0.62, 0.70, 0.82), 0.55) * rim * 0.12;
}
"""

static var _shader: Shader = null
static var _cache: Dictionary = {}
static var _wetness := 0.0
static var _night := 0.0


## Shader compartido (se crea una vez y lo reutilizan todos los coches).
static func shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = SHADER_CODE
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
	var material := ShaderMaterial.new()
	material.shader = shader()
	material.set_shader_parameter("albedo_color", base)
	material.set_shader_parameter("metallic_amount", metallic)
	material.set_shader_parameter("roughness_amount", lerpf(0.22, 0.6, wear))
	material.set_shader_parameter("fresnel_amount", lerpf(0.45, 0.16, wear))
	material.set_shader_parameter("flake_amount", float(CLASS_FLAKE.get(model, 0.4)))
	material.set_shader_parameter("wear", wear)
	material.set_shader_parameter("wetness", _wetness)
	material.set_shader_parameter("night", _night)
	_cache[key] = material
	return material


## Lluvia (0..1) y noche (0..1) para todas las pinturas de la caché. Solo
## escribe si cambian; WetLook ya agrupa los pasos pequeños del reloj.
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
