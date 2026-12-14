class_name GripModifierStack
extends RefCounted

## Separates nominal tire grip from garage upgrades and weather multipliers
## so mod_garage and weather_system never overwrite each other (Anexo B #7).

const META_NOMINAL: StringName = &"liberty_nominal_grip"
const META_GARAGE: StringName = &"liberty_garage_mult"
const META_WEATHER: StringName = &"liberty_weather_mult"
const DEFAULT_GRIP: float = 1.85
const MIN_GRIP: float = 0.25
const MAX_GRIP: float = 4.50


static func ensure_initialized(target: Node, current_grip: float = DEFAULT_GRIP) -> float:
	if not is_instance_valid(target):
		return clampf(current_grip, MIN_GRIP, MAX_GRIP)
	if not target.has_meta(META_NOMINAL):
		var safe_base: float = clampf(current_grip, MIN_GRIP, MAX_GRIP)
		target.set_meta(META_NOMINAL, safe_base)
	if not target.has_meta(META_GARAGE):
		target.set_meta(META_GARAGE, 1.0)
	if not target.has_meta(META_WEATHER):
		target.set_meta(META_WEATHER, 1.0)
	return compute_effective_grip(target)


static func set_nominal_grip(target: Node, nominal_grip: float) -> float:
	if not is_instance_valid(target):
		return clampf(nominal_grip, MIN_GRIP, MAX_GRIP)
	ensure_initialized(target, nominal_grip)
	target.set_meta(META_NOMINAL, clampf(nominal_grip, MIN_GRIP, MAX_GRIP))
	return compute_effective_grip(target)


static func set_garage_multiplier(
	target: Node, mult: float, fallback_grip: float = DEFAULT_GRIP
) -> float:
	if not is_instance_valid(target):
		return clampf(fallback_grip * mult, MIN_GRIP, MAX_GRIP)
	ensure_initialized(target, fallback_grip)
	target.set_meta(META_GARAGE, clampf(mult, 0.20, 3.00))
	return compute_effective_grip(target)


static func set_weather_multiplier(
	target: Node, mult: float, fallback_grip: float = DEFAULT_GRIP
) -> float:
	if not is_instance_valid(target):
		return clampf(fallback_grip * mult, MIN_GRIP, MAX_GRIP)
	ensure_initialized(target, fallback_grip)
	target.set_meta(META_WEATHER, clampf(mult, 0.20, 2.00))
	return compute_effective_grip(target)


static func compute_effective_grip(target: Node) -> float:
	if not is_instance_valid(target):
		return DEFAULT_GRIP
	var nominal: float = float(target.get_meta(META_NOMINAL, DEFAULT_GRIP))
	var garage_mult: float = float(target.get_meta(META_GARAGE, 1.0))
	var weather_mult: float = float(target.get_meta(META_WEATHER, 1.0))
	return clampf(nominal * garage_mult * weather_mult, MIN_GRIP, MAX_GRIP)


static func get_nominal_grip(target: Node) -> float:
	if not is_instance_valid(target):
		return DEFAULT_GRIP
	return float(target.get_meta(META_NOMINAL, DEFAULT_GRIP))
