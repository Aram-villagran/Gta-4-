extends RefCounted
## Ajuste de conducción por arquetipo: cómo derrapa con freno de mano
## (handbrake_drift.gd) y si necesita ayuda en los bordillos (curb_assist.gd). No
## toca par, masa ni frenos: el 0-100 y la frenada en recta son los de siempre.
##  - slip: ángulo de deriva que persigue el coche (rad). La física sostiene, en el
##    orden de la tabla, unos 35°, 33°, 41°, 48° y 30°.
##  - yaw: piso de guiñada al entrar en la deriva (rad/s).
##  - recovery: rapidez con la que endereza al soltar.
##  - rear_brake: freno trasero que queda girando a tope (menos = más inercia).
##  - curb: ayuda para subir bordillos con el morro bajo. Solo la van la necesita: su
##    carrocería queda a 0.15 m y el bordillo, de 0.18 m, la dejaba clavada.

const MxFleetIdentity := preload("res://scripts/vehicle/mx_fleet_identity.gd")

## Un perfil por arquetipo, en el orden de MxFleetIdentity.Archetype.
const PROFILES: Array[Dictionary] = [
	{"slip": 0.60, "yaw": 0.38, "recovery": 3.0, "rear_brake": 1.0, "curb": 0.0},
	{"slip": 0.56, "yaw": 0.34, "recovery": 3.0, "rear_brake": 1.0, "curb": 0.0},
	{"slip": 0.69, "yaw": 0.42, "recovery": 2.5, "rear_brake": 0.93, "curb": 0.0},
	{"slip": 0.80, "yaw": 0.52, "recovery": 2.0, "rear_brake": 0.85, "curb": 0.0},
	{"slip": 0.51, "yaw": 0.31, "recovery": 3.0, "rear_brake": 1.0, "curb": 0.8},
]
## El sedán propio, «el tacón»: mucho ángulo y conserva la inercia.
const OWN_SEDAN := {"slip": 0.80, "yaw": 0.52, "recovery": 2.0, "rear_brake": 0.85}


## Perfil de una clase o alias. Se consulta al montar el coche, nunca por tick.
## Una clase desconocida conduce como el compacto.
static func profile_for(vehicle_class: String) -> Dictionary:
	return PROFILES[maxi(MxFleetIdentity.archetype_of(vehicle_class), 0)]
