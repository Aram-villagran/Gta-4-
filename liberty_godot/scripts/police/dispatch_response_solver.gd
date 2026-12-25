extends RefCounted
## Códigos de Despacho: lo que lee el jugador en lugar de las estrellas. No hay
## umbrales propios: el código es el nivel real de WantedManager.stars, que sale
## de ThreatRules (RISE con histéresis). Todo es puro y sin estado.

const ThreatRules := preload("res://scripts/police/threat_rules.gd")

## Respuesta que trae cada código, según police_escalation.gd: retenes y K-9
## desde el 3, helicóptero en el 5 y blindado en el 6.
const LABELS: Array[String] = ["SIN REPORTE", "AVISO", "PERSECUCIÓN", "RETENES",
	"TÁCTICO", "APOYO AÉREO", "CONTENCIÓN"]
## Amenaza que se quita al despistar a la policía con otro coche.
const VEHICLE_SWAP_RELIEF := 18.0
## Niveles que baja el reporte al reparar y repintar el coche en el taller.
const WORKSHOP_RELIEF := 3


static func threat_to_dispatch_code(threat: float, current: int) -> int:
	return ThreatRules.stars_for(threat, current)


static func format_hud_status(code: int, seen: bool) -> String:
	var level := clampi(code, 0, LABELS.size() - 1)
	if level == 0:
		return LABELS[0]
	return "CÓDIGO %d · %s (%s)" % [level, LABELS[level],
		"CONFIRMADO" if seen else "BÚSQUEDA"]


## Código que queda después de pasar por el taller.
static func workshop_code(code: int) -> int:
	return maxi(code - WORKSHOP_RELIEF, 0)


## Amenaza tras cambiar de coche: a la vista de la policía no sirve de nada.
static func apply_vehicle_swap_evasion(threat: float, seen: bool) -> float:
	return threat if seen else ThreatRules.clamp_threat(threat - VEHICLE_SWAP_RELIEF)
