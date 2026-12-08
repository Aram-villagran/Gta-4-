extends RefCounted
## Perfiles de conducción por clase de vehículo: masa, tracción, caja, par y
## techo de velocidad. La fábrica de tráfico y la patrulla los consultan para
## que cada clase se comporte distinto sin duplicar escenas.

const VehicleCatalog := preload("res://scripts/vehicle/vehicle_catalog.gd")

const PROFILES := {
	"sedan": {
		"label": "Sedán clásico", "mass": 1400.0, "awd": false,
		"gears": [3.60, 2.30, 1.60, 1.20, 0.95, 0.78], "final": 3.70,
		"torque": 335.0, "max_rpm": 6500.0, "upshift": 5900.0,
		"downshift": 1800.0, "top_kmh": 125.0, "suspension": "44/38",
	},
	"sports": {
		"label": "Coupé deportivo", "mass": 1260.0, "awd": false,
		"gears": [3.20, 2.10, 1.52, 1.18, 0.94, 0.76], "final": 4.10,
		"torque": 430.0, "max_rpm": 7800.0, "upshift": 7100.0,
		"downshift": 2400.0, "top_kmh": 162.0, "suspension": "56/52",
	},
	"suv": {
		"label": "SUV pesada", "mass": 2150.0, "awd": true,
		"gears": [3.90, 2.40, 1.66, 1.22, 0.96, 0.80], "final": 3.90,
		"torque": 420.0, "max_rpm": 6000.0, "upshift": 5400.0,
		"downshift": 1700.0, "top_kmh": 140.0, "suspension": "50/46",
	},
	"truck": {
		"label": "Camión de carga", "mass": 4800.0, "awd": false,
		"gears": [4.80, 2.90, 1.90, 1.35, 1.00, 0.82], "final": 4.60,
		"torque": 780.0, "max_rpm": 4200.0, "upshift": 3600.0,
		"downshift": 1200.0, "top_kmh": 98.0, "suspension": "42/40",
	},
	"patrol": {
		"label": "Patrulla interceptora", "mass": 1520.0, "awd": false,
		"gears": [3.50, 2.20, 1.55, 1.18, 0.94, 0.78], "final": 3.95,
		"torque": 395.0, "max_rpm": 6800.0, "upshift": 6100.0,
		"downshift": 1900.0, "top_kmh": 150.0, "suspension": "52/48",
	},
}


static func names() -> Array:
	return PROFILES.keys()


## Perfil heredado o, si no existe, uno derivado del catálogo paramétrico.
static func profile_for(key: String) -> Dictionary:
	if PROFILES.has(key):
		return PROFILES[key]
	var model := VehicleCatalog.model(key)
	if model.is_empty():
		return PROFILES["sedan"]
	return {
		"label": model["label"], "mass": model["masa_kg"],
		"awd": String(model["traccion"]) == "AWD",
		"gears": model["relaciones_marcha"], "final": model["caja_final"],
		"torque": model["par_max_nm"], "peak_rpm": float(model["rpm_max"]) * 0.65,
		"max_rpm": model["rpm_max"], "upshift": model["rpm_upshift"],
		"downshift": model["rpm_downshift"],
		"top_kmh": model["velocidad_max_kmh"],
		"suspension": "%d/%d" % [int(model["rigidez_suspension"]),
			int(model["amortiguacion"]["compression"] * 100.0)],
	}


## Datos que el drivetrain sabe aplicar (relaciones, grupo, par y cortes).
static func drivetrain_data(key: String) -> Dictionary:
	var p := profile_for(key)
	var data := {
		"gears": p["gears"], "final": p["final"], "torque": p["torque"],
		"max_rpm": p["max_rpm"], "upshift": p["upshift"],
		"downshift": p["downshift"],
	}
	# Solo el catálogo aporta peak_rpm; los perfiles heredados no cambian.
	if p.has("peak_rpm"):
		data["peak_rpm"] = p["peak_rpm"]
	return data


## Aplica el perfil al drivetrain del vehículo si lo expone como propiedad.
static func apply_drivetrain(body: VehicleBody3D, key: String) -> void:
	if body == null:
		return
	var drivetrain = body.get("drivetrain")
	if drivetrain != null and drivetrain.has_method("set_profile"):
		drivetrain.set_profile(drivetrain_data(key))


## Ruedas tractoras según la clase: delantera y trasera en AWD, solo trasera
## en el resto (la calibración base del sedán).
static func wheels_drive(body: VehicleBody3D, key: String) -> bool:
	return bool(profile_for(key).get("awd", false))


static func top_speed_kmh(key: String) -> float:
	return float(profile_for(key)["top_kmh"])


static func mass_kg(key: String) -> float:
	return float(profile_for(key)["mass"])
