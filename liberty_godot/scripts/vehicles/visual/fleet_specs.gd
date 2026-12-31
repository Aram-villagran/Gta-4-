extends RefCounted
## Medidas visuales de los vehículos que no salen de traffic_factory. "ground" es
## la altura del suelo respecto al origen con la suspensión asentada (en los de
## física) o cero (en los de emergencia, que se mueven por datos).

const Archetype := BezierBodyProfile.Archetype
const SPECS := {
	"player": {"model": "sedan", "archetype": Archetype.SEDAN, "body": Vector3(1.8, 1.45, 4.3),
		"ground": -0.87, "radius": 0.33, "track": 0.775, "front_z": -1.3, "rear_z": 1.3},
	"traffic_sedan": {"model": "sedan", "archetype": Archetype.SEDAN,
		"body": Vector3(1.8, 1.45, 4.3), "ground": -0.8425, "radius": 0.33, "track": 0.775,
		"front_z": -1.3, "rear_z": 1.3},
	"patrol": {"model": "patrol", "archetype": Archetype.PATROL, "body": Vector3(1.88, 1.5, 4.6),
		"ground": -0.88, "radius": 0.34, "track": 0.8, "front_z": -1.4, "rear_z": 1.4},
	"patrol_tx": {"model": "patrol_tx", "archetype": Archetype.PATROL,
		"body": Vector3(1.88, 1.5, 4.6), "ground": -0.88, "radius": 0.34, "track": 0.8,
		"front_z": -1.4, "rear_z": 1.4},
	"armored": {"model": "armored", "archetype": Archetype.ARMORED, "body": Vector3(2.6, 2.95, 6.5),
		"ground": -1.296, "radius": 0.5, "track": 1.15, "front_z": -2.2, "rear_z": 2.2},
	"fire": {"model": "fire", "archetype": Archetype.TRUCK, "body": Vector3(2.4, 2.8, 7.0),
		"cab": Vector3(2.4, 2.7, 2.5), "ground": 0.0, "radius": 0.55, "track": 1.03,
		"front_z": -2.35, "rear_z": 2.35},
	"ambulance": {"model": "ambulance", "archetype": Archetype.VAN, "body": Vector3(2.1, 2.45, 5.4),
		"ground": 0.0, "radius": 0.45, "track": 0.95, "front_z": -1.7, "rear_z": 1.7},
}


static func of(kind: String) -> Dictionary:
	return SPECS[kind]


static func all() -> Array:
	return SPECS.values()
