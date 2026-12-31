class_name HarborWaveSolver
extends RefCounted
## Superficie del agua por volumen: `volume` es el índice de `CorridorMap.WATER_RECT`
## (El Rejón o Río Bravo). Con -1, o fuera del rectángulo, el punto está en seco.

const CorridorMap := preload("res://scripts/corridor/corridor_map.gd")
const DRY := -1
## Metros desde la orilla hasta los que el oleaje va creciendo.
const SHORE_BLEND_M := 8.0

## Presa y río son agua mansa: la lámina visible es plana con rizo de sombreador, así
## que la ola solo mece al coche unos centímetros.
const W1_AMP := 0.06
const W1_KX := 0.19
const W1_KZ := 0.08
const W1_SPEED := 1.45

const W2_AMP := 0.03
const W2_KX := -0.14
const W2_KZ := 0.27
const W2_SPEED := 2.10

const W3_AMP := 0.012
const W3_KX := 0.36
const W3_KZ := -0.31
const W3_SPEED := 3.25


static func sanitize_float(value: float, fallback: float) -> float:
	if is_nan(value) or is_inf(value):
		return fallback
	return value


static func is_volume(volume: int) -> bool:
	return volume >= 0 and volume < CorridorMap.WATER_RECT.size()


## Nivel en calma del volumen. Sin volumen no hay nivel: devuelve menos infinito para
## que cualquier punto quede por encima.
static func rest_level(volume: int) -> float:
	return CorridorMap.WATER_LEVEL[volume] if is_volume(volume) else -INF


## 0 en seco y de 0.15 a 1 según lo lejos que quede la orilla más cercana.
static func compute_shore_attenuation(world_x: float, world_z: float, volume: int) -> float:
	if not is_volume(volume):
		return 0.0
	var rect: Rect2 = CorridorMap.WATER_RECT[volume]
	var to_x := minf(world_x - rect.position.x, rect.end.x - world_x)
	var to_z := minf(world_z - rect.position.y, rect.end.y - world_z)
	var inside := minf(to_x, to_z)
	return 0.0 if inside < 0.0 else clampf(inside / SHORE_BLEND_M, 0.15, 1.0)


static func is_in_water_zone(world_pos: Vector3, volume: int) -> bool:
	return is_volume(volume) and CorridorMap.WATER_RECT[volume].has_point(
		Vector2(world_pos.x, world_pos.z))


static func sample_water_height(world_x: float, world_z: float, time_s: float,
		volume: int) -> float:
	var wx := sanitize_float(world_x, 0.0)
	var wz := sanitize_float(world_z, 0.0)
	var t := sanitize_float(time_s, 0.0)
	var atten := compute_shore_attenuation(wx, wz, volume)
	if atten <= 0.0:
		return rest_level(volume)
	var p1 := wx * W1_KX + wz * W1_KZ - t * W1_SPEED
	var p2 := wx * W2_KX + wz * W2_KZ - t * W2_SPEED
	var p3 := wx * W3_KX + wz * W3_KZ - t * W3_SPEED
	var wave_sum := sin(p1) * W1_AMP + sin(p2) * W2_AMP + sin(p3) * W3_AMP
	return rest_level(volume) + wave_sum * atten


static func compute_submersion_depth(world_pos: Vector3, time_s: float,
		volume: int) -> float:
	if not is_in_water_zone(world_pos, volume):
		return 0.0
	var wy := sanitize_float(world_pos.y, 0.0)
	return maxf(0.0, sample_water_height(world_pos.x, world_pos.z, time_s, volume) - wy)


static func compute_wake_intensity(speed_mps: float, submersion_m: float) -> float:
	var spd := maxf(0.0, sanitize_float(speed_mps, 0.0))
	var sub := maxf(0.0, sanitize_float(submersion_m, 0.0))
	if sub <= 0.01 or spd <= 0.25:
		return 0.0
	var depth_factor := clampf(sub / 0.65, 0.2, 1.0)
	var speed_factor := clampf(spd / 14.0, 0.0, 1.0)
	return depth_factor * speed_factor
