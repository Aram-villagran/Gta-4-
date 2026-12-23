class_name DynamicEncounterSolver
extends RefCounted
## Encuentros dinámicos: cuándo sale uno, de qué tipo y en qué acera. Cálculo
## puro y determinista. evaluate_encounter() reserva memoria: se llama con un
## temporizador y solo si can_trigger_encounter() da paso, nunca por frame.

const CityConfig := preload("res://scripts/world/city_config.gd")
const Contracts := preload("res://scripts/world/street_contract_solver.gd")

enum EncounterKind {
	NONE = 0,
	BROKEN_DOWN_MOTORIST = 1,
	STREET_FOOD_RUSH = 2,
	IMPROVISED_SPRINT_CHALLENGE = 3,
	LOST_CARGO_CRATE = 4
}

const MIN_COOLDOWN_S := 75.0
const MIN_DISTANCE_M := 180.0
const MAX_ALLOWED_DISPATCH_CODE := 1
## Más cerca que esto, el encuentro aparecería delante del jugador.
const MIN_SPAWN_M := 30.0


static func _sanitize_non_neg(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return maxf(0.0, value)


static func can_trigger_encounter(elapsed_since_last_s: float, dist_from_last_m: float,
		dispatch_code: int, has_active_contract: bool) -> bool:
	if has_active_contract:
		return false
	if dispatch_code > MAX_ALLOWED_DISPATCH_CODE:
		return false
	var dt := _sanitize_non_neg(elapsed_since_last_s, 0.0)
	var dist := _sanitize_non_neg(dist_from_last_m, 0.0)
	return dt >= MIN_COOLDOWN_S and dist >= MIN_DISTANCE_M


static func pick_encounter_kind(district: StringName, roll: int) -> int:
	var r := posmod(roll, 100)
	match district:
		&"industrial":
			if r < 50:
				return EncounterKind.LOST_CARGO_CRATE
			if r < 85:
				return EncounterKind.BROKEN_DOWN_MOTORIST
			return EncounterKind.IMPROVISED_SPRINT_CHALLENGE
		&"puerto":
			if r < 45:
				return EncounterKind.LOST_CARGO_CRATE
			if r < 80:
				return EncounterKind.STREET_FOOD_RUSH
			return EncounterKind.BROKEN_DOWN_MOTORIST
		&"centro":
			if r < 45:
				return EncounterKind.IMPROVISED_SPRINT_CHALLENGE
			if r < 85:
				return EncounterKind.STREET_FOOD_RUSH
			return EncounterKind.BROKEN_DOWN_MOTORIST
		_:
			if r < 50:
				return EncounterKind.BROKEN_DOWN_MOTORIST
			if r < 85:
				return EncounterKind.STREET_FOOD_RUSH
			return EncounterKind.IMPROVISED_SPRINT_CHALLENGE


## Patio de la primera manzana libre alrededor del jugador, o Vector3.INF. En el
## centro del núcleo no hay vecinas libres: entonces busca a dos manzanas.
static func compute_encounter_anchor(player_pos: Vector3, roll: int) -> Vector3:
	if not CityConfig.inside_map(player_pos):
		return Vector3.INF
	var block := CityConfig.chunk_at(player_pos)
	for reach in range(1, 3):
		for stop in Contracts.ring_stops(block, roll, Contracts.RING.size(), reach, false):
			if stop.distance_to(player_pos) >= MIN_SPAWN_M:
				return stop
	return Vector3.INF


static func evaluate_encounter(district: StringName, player_pos: Vector3,
		elapsed_since_last_s: float, dist_from_last_m: float, dispatch_code: int,
		has_active_contract: bool, seed_roll: int) -> Dictionary:
	var anchor := Vector3.INF
	if can_trigger_encounter(elapsed_since_last_s, dist_from_last_m, dispatch_code,
			has_active_contract):
		anchor = compute_encounter_anchor(player_pos, seed_roll)
	if not anchor.is_finite():
		return {"triggered": false, "kind": EncounterKind.NONE}
	var kind := pick_encounter_kind(district, seed_roll)
	return {
		"triggered": true,
		"kind": kind,
		"anchor_pos": anchor,
		"reward": 280 + kind * 95
	}
