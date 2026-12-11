extends RefCounted
## Catálogo paramétrico de vehículos de Liberty: masa, batalla, reparto de
## peso, motor, caja, suspensión, agarre, frenos y geometría de ensamblaje.
## Es una tabla pura de datos, sin nodos, autoloads ni estado mutable; la
## fábrica de vehículos y la CLI consultan estas funciones estáticas.
##
## Decisiones de formato:
## - amortiguacion es un Dictionary {"compression", "relaxation"} porque
##   VehicleWheel3D expone dos coeficientes y así se evita el orden posicional.
## - Los arrays de MODELS son literales; model() devuelve una copia profunda
##   con relaciones_marcha como Array[float] y paleta_colores como Array[Color].
## - El solver actual (VehicleBody3D + traffic_factory) solo cablea tracción
##   trasera o total: su booleano "awd" activa ambos ejes y no existe un modo
##   solo-delantero. Por eso corolla y hatch_econ se declaran "RWD" para no
##   romper la fábrica actual; cámbialos a "FWD" cuando la fábrica sepa poner
##   use_as_traction únicamente en las ruedas delanteras.
## - Los ids heredados sedan, suv, sports, truck y tow siguen resolviendo por
##   ALIASES; no se han eliminado ni se toca traffic_factory.

const MODELS := {
	"aston_gt": {
		"label": "Gran Turismo V12", "tier_economico": "LUXURY",
		"precio_estimado": 220000, "durabilidad_motor": 0.85,
		"masa_kg": 1990.0, "batalla_m": 2.99, "reparto_peso_delantero": 0.49,
		"par_max_nm": 620.0, "rpm_max": 7200.0,
		"relaciones_marcha": [3.10, 2.05, 1.48, 1.15, 0.92, 0.76],
		"caja_final": 3.55, "rpm_upshift": 6800.0, "rpm_downshift": 2600.0,
		"rigidez_suspension": 58.0,
		"amortiguacion": {"compression": 0.32, "relaxation": 0.42},
		"agarre_lateral": 1.18, "drag_cd": 0.33, "frenada_max": 12800.0,
		"traccion": "RWD", "velocidad_max_kmh": 305.0,
		"largo_m": 5.02, "ancho_m": 1.93, "alto_m": 1.36,
		"radio_rueda_m": 0.35, "via_m": 1.66,
		"color_principal": Color(0.05, 0.24, 0.13),
		"paleta_colores": [
			Color(0.05, 0.24, 0.13), Color(0.72, 0.74, 0.76),
			Color(0.04, 0.04, 0.045)],
	},
	"ls400": {
		"label": "Berlina ejecutiva V8", "tier_economico": "EXECUTIVE",
		"precio_estimado": 65000, "durabilidad_motor": 0.95,
		"masa_kg": 1820.0, "batalla_m": 2.85, "reparto_peso_delantero": 0.54,
		"par_max_nm": 400.0, "rpm_max": 6000.0,
		"relaciones_marcha": [3.40, 2.10, 1.48, 1.08, 0.82],
		"caja_final": 3.30, "rpm_upshift": 5600.0, "rpm_downshift": 2100.0,
		"rigidez_suspension": 38.0,
		"amortiguacion": {"compression": 0.24, "relaxation": 0.36},
		"agarre_lateral": 0.98, "drag_cd": 0.30, "frenada_max": 9800.0,
		"traccion": "RWD", "velocidad_max_kmh": 250.0,
		"largo_m": 4.99, "ancho_m": 1.82, "alto_m": 1.42,
		"radio_rueda_m": 0.34, "via_m": 1.56,
		"color_principal": Color(0.93, 0.93, 0.90),
		"paleta_colores": [
			Color(0.93, 0.93, 0.90), Color(0.72, 0.65, 0.51),
			Color(0.05, 0.05, 0.055)],
	},
	"corolla": {
		"label": "Sedán compacto", "tier_economico": "ECONOMY",
		"precio_estimado": 22000, "durabilidad_motor": 1.0,
		"masa_kg": 1280.0, "batalla_m": 2.60, "reparto_peso_delantero": 0.60,
		"par_max_nm": 210.0, "rpm_max": 6200.0,
		"relaciones_marcha": [3.54, 2.05, 1.38, 1.03, 0.82, 0.68],
		"caja_final": 3.85, "rpm_upshift": 5800.0, "rpm_downshift": 1900.0,
		"rigidez_suspension": 44.0,
		"amortiguacion": {"compression": 0.26, "relaxation": 0.34},
		"agarre_lateral": 1.02, "drag_cd": 0.29, "frenada_max": 7800.0,
		"traccion": "RWD", "velocidad_max_kmh": 195.0,
		"largo_m": 4.63, "ancho_m": 1.78, "alto_m": 1.44,
		"radio_rueda_m": 0.31, "via_m": 1.52,
		"color_principal": Color(0.92, 0.92, 0.90),
		"paleta_colores": [
			Color(0.92, 0.92, 0.90), Color(0.64, 0.65, 0.66),
			Color(0.10, 0.18, 0.32)],
	},
	"hatch_econ": {
		"label": "Compacto urbano", "tier_economico": "ECONOMY",
		"precio_estimado": 14500, "durabilidad_motor": 1.0,
		"masa_kg": 1050.0, "batalla_m": 2.45, "reparto_peso_delantero": 0.62,
		"par_max_nm": 170.0, "rpm_max": 6400.0,
		"relaciones_marcha": [3.62, 2.08, 1.40, 1.05, 0.84, 0.69],
		"caja_final": 3.95, "rpm_upshift": 5900.0, "rpm_downshift": 1900.0,
		"rigidez_suspension": 43.0,
		"amortiguacion": {"compression": 0.25, "relaxation": 0.33},
		"agarre_lateral": 1.04, "drag_cd": 0.30, "frenada_max": 7000.0,
		"traccion": "RWD", "velocidad_max_kmh": 175.0,
		"largo_m": 3.95, "ancho_m": 1.72, "alto_m": 1.50,
		"radio_rueda_m": 0.30, "via_m": 1.48,
		"color_principal": Color(0.78, 0.18, 0.12),
		"paleta_colores": [
			Color(0.78, 0.18, 0.12), Color(0.90, 0.90, 0.88),
			Color(0.16, 0.30, 0.52)],
	},
	"suv_family": {
		"label": "SUV familiar", "tier_economico": "FAMILY",
		"precio_estimado": 48000, "durabilidad_motor": 0.92,
		"masa_kg": 2050.0, "batalla_m": 2.85, "reparto_peso_delantero": 0.57,
		"par_max_nm": 420.0, "rpm_max": 6200.0,
		"relaciones_marcha": [3.80, 2.30, 1.58, 1.18, 0.92, 0.76],
		"caja_final": 3.70, "rpm_upshift": 5600.0, "rpm_downshift": 1900.0,
		"rigidez_suspension": 48.0,
		"amortiguacion": {"compression": 0.30, "relaxation": 0.40},
		"agarre_lateral": 1.06, "drag_cd": 0.36, "frenada_max": 10500.0,
		"traccion": "AWD", "velocidad_max_kmh": 210.0,
		"largo_m": 4.80, "ancho_m": 1.90, "alto_m": 1.75,
		"radio_rueda_m": 0.37, "via_m": 1.64,
		"color_principal": Color(0.55, 0.58, 0.60),
		"paleta_colores": [
			Color(0.55, 0.58, 0.60), Color(0.90, 0.90, 0.88),
			Color(0.08, 0.12, 0.20)],
	},
	"van_cargo": {
		"label": "Furgoneta de reparto", "tier_economico": "COMMERCIAL",
		"precio_estimado": 38000, "durabilidad_motor": 0.98,
		"masa_kg": 2400.0, "batalla_m": 3.10, "reparto_peso_delantero": 0.62,
		"par_max_nm": 350.0, "rpm_max": 4000.0,
		"relaciones_marcha": [4.20, 2.60, 1.75, 1.25, 0.95, 0.80],
		"caja_final": 4.10, "rpm_upshift": 3600.0, "rpm_downshift": 1400.0,
		"rigidez_suspension": 42.0,
		"amortiguacion": {"compression": 0.32, "relaxation": 0.44},
		"agarre_lateral": 1.00, "drag_cd": 0.42, "frenada_max": 9000.0,
		"traccion": "RWD", "velocidad_max_kmh": 160.0,
		"largo_m": 5.40, "ancho_m": 2.02, "alto_m": 2.30,
		"radio_rueda_m": 0.36, "via_m": 1.72,
		"color_principal": Color(0.90, 0.90, 0.88),
		"paleta_colores": [
			Color(0.90, 0.90, 0.88), Color(0.58, 0.60, 0.62),
			Color(0.14, 0.24, 0.40)],
	},
	"super_exotic": {
		"label": "Deportivo exótico", "tier_economico": "EXOTIC",
		"precio_estimado": 310000, "durabilidad_motor": 0.78,
		"masa_kg": 1450.0, "batalla_m": 2.65, "reparto_peso_delantero": 0.43,
		"par_max_nm": 700.0, "rpm_max": 8500.0,
		"relaciones_marcha": [3.25, 2.10, 1.55, 1.20, 0.95, 0.78],
		"caja_final": 3.45, "rpm_upshift": 8100.0, "rpm_downshift": 3000.0,
		"rigidez_suspension": 62.0,
		"amortiguacion": {"compression": 0.34, "relaxation": 0.40},
		"agarre_lateral": 1.28, "drag_cd": 0.31, "frenada_max": 13000.0,
		"traccion": "RWD", "velocidad_max_kmh": 330.0,
		"largo_m": 4.55, "ancho_m": 1.98, "alto_m": 1.18,
		"radio_rueda_m": 0.34, "via_m": 1.68,
		"color_principal": Color(0.93, 0.71, 0.06),
		"paleta_colores": [
			Color(0.93, 0.71, 0.06), Color(0.62, 0.05, 0.04),
			Color(0.03, 0.03, 0.035)],
	},
}

## Alias -> id canónico. La CLI puede escribir "aston martin" o "SUV"; la
## normalización convierte espacios y guiones en guiones bajos. Los ids
## heredados del tráfico permanecen vivos aquí, sin tocar la fábrica.
const ALIASES := {
	"aston": "aston_gt", "aston_martin": "aston_gt", "astonmartin": "aston_gt",
	"gt": "aston_gt",
	"lexus": "ls400", "ls": "ls400", "lexus_ls400": "ls400",
	"corolla": "corolla", "toyota_corolla": "corolla",
	"hatch": "hatch_econ", "hatchback": "hatch_econ", "compact": "hatch_econ",
	"econ": "hatch_econ",
	"suv_family": "suv_family", "family": "suv_family",
	"family_suv": "suv_family", "crossover": "suv_family",
	"van": "van_cargo", "cargo": "van_cargo", "delivery": "van_cargo",
	"exotic": "super_exotic", "supercar": "super_exotic",
	"super": "super_exotic",
	# Compatibilidad con los ids anteriores de tráfico y grúa.
	"sedan": "corolla", "suv": "suv_family", "sports": "super_exotic",
	"truck": "van_cargo", "tow": "van_cargo",
}


## Ids canónicos en el orden del catálogo (sin alias heredados).
static func ids() -> Array[String]:
	var out: Array[String] = []
	for key in MODELS.keys():
		out.append(String(key))
	return out


## Cierto tanto para ids canónicos como para cualquier alias registrado.
static func has(id: String) -> bool:
	return resolve(id) != ""


## Devuelve el id canónico de un id o alias, o "" si no existe.
static func resolve(id: String) -> String:
	var key := _normalize(id)
	if MODELS.has(key):
		return key
	var target := String(ALIASES.get(key, ""))
	return target if MODELS.has(target) else ""


## Copia profunda del modelo canónico, con los arrays ya tipados. {} si no
## existe. La copia evita que la fábrica pueda mutar el catálogo compartido.
static func model(id: String) -> Dictionary:
	var canonical := resolve(id)
	if canonical == "":
		return {}
	var data: Dictionary = MODELS[canonical]
	data = data.duplicate(true)
	data["relaciones_marcha"] = _float_array(data.get("relaciones_marcha", []))
	data["paleta_colores"] = _color_array(data.get("paleta_colores", []))
	return data


## Copia del mapa de alias, para que la CLI pueda listarlos sin exponer el const.
static func alias_map() -> Dictionary:
	return ALIASES.duplicate(true)


static func tier(id: String) -> String:
	return String(model(id).get("tier_economico", ""))


static func price(id: String) -> float:
	return float(model(id).get("precio_estimado", 0.0))


## Minúsculas y separadores homogéneos: "Aston Martin" -> "aston_martin".
static func _normalize(id: String) -> String:
	return id.strip_edges().to_lower().replace(" ", "_").replace("-", "_")


static func _float_array(source: Array) -> Array[float]:
	var out: Array[float] = []
	for value in source:
		out.append(float(value))
	return out


static func _color_array(source: Array) -> Array[Color]:
	var out: Array[Color] = []
	for value in source:
		var color: Color = value
		out.append(color)
	return out
