extends RefCounted
## Caja automática de seis marchas y curva de par del sedán de referencia.
## Puerto directo de legacy_cpp/game/src/drivetrain.cpp: mismas constantes,
## mismo orden de decisión y mismo corte de par durante el cambio.

const GEAR_RATIOS: Array[float] = [3.60, 2.30, 1.60, 1.20, 0.95, 0.78]
const IDLE_RPM := 850.0
const MAX_RPM := 6500.0
const PEAK_TORQUE := 335.0
const PEAK_TORQUE_RPM := 4200.0
const FINAL_DRIVE := 3.70
const DRIVE_EFFICIENCY := 0.85
const UPSHIFT_RPM := 5900.0
const DOWNSHIFT_RPM := 1800.0
const SHIFT_TIME := 0.20
const WHEEL_RADIUS := 0.33

const IDLE_TORQUE_FACTOR := 0.55
const PEAK_TORQUE_FACTOR := 1.0
const LIMIT_TORQUE_FACTOR := 0.75
const MIN_UPSHIFT_THROTTLE := 0.1
const MIN_DOWNSHIFT_SPEED := 0.5

var gear := 1
var rpm := IDLE_RPM
var wheel_torque := 0.0
var upshifts := 0
var downshifts := 0
var shifts: Array[Dictionary] = []
var _shift_timer := 0.0


func update(throttle: float, speed: float, delta: float) -> void:
	var clamped := clampf(throttle, 0.0, 1.0)
	var abs_speed := absf(speed)
	rpm = _rpm_for(gear, speed)

	if _shift_timer <= 0.0:
		if rpm > UPSHIFT_RPM and gear < GEAR_RATIOS.size() and clamped > MIN_UPSHIFT_THROTTLE:
			_record_shift(gear, gear + 1, rpm, _rpm_for(gear + 1, speed))
			gear += 1
			upshifts += 1
			_shift_timer = SHIFT_TIME
			rpm = _rpm_for(gear, speed)
		elif rpm < DOWNSHIFT_RPM and gear > 1 and abs_speed > MIN_DOWNSHIFT_SPEED:
			_record_shift(gear, gear - 1, rpm, _rpm_for(gear - 1, speed))
			gear -= 1
			downshifts += 1
			_shift_timer = SHIFT_TIME
			rpm = _rpm_for(gear, speed)

	if _shift_timer > 0.0:
		wheel_torque = 0.0
		_shift_timer = maxf(_shift_timer - delta, 0.0)
		return

	if rpm >= MAX_RPM - 1.0:
		wheel_torque = 0.0
		return

	wheel_torque = _wheel_torque_for(gear, rpm, clamped)


func _rpm_for(target_gear: int, speed: float) -> float:
	var index := clampi(target_gear, 1, GEAR_RATIOS.size()) - 1
	var ratio: float = GEAR_RATIOS[index]
	var wheel_omega := absf(speed) / WHEEL_RADIUS
	var raw := wheel_omega * ratio * FINAL_DRIVE * 60.0 / (2.0 * PI)
	return clampf(raw, IDLE_RPM, MAX_RPM)


func _torque_factor(value: float) -> float:
	if value <= PEAK_TORQUE_RPM:
		var span := PEAK_TORQUE_RPM - IDLE_RPM
		if span <= 0.0:
			return PEAK_TORQUE_FACTOR
		var t := clampf((value - IDLE_RPM) / span, 0.0, 1.0)
		return IDLE_TORQUE_FACTOR + t * (PEAK_TORQUE_FACTOR - IDLE_TORQUE_FACTOR)
	var top_span := maxf(MAX_RPM, PEAK_TORQUE_RPM) - PEAK_TORQUE_RPM
	if top_span <= 0.0:
		return LIMIT_TORQUE_FACTOR
	var t := clampf((value - PEAK_TORQUE_RPM) / top_span, 0.0, 1.0)
	return PEAK_TORQUE_FACTOR + t * (LIMIT_TORQUE_FACTOR - PEAK_TORQUE_FACTOR)


func _wheel_torque_for(target_gear: int, value: float, throttle: float) -> float:
	var index := clampi(target_gear, 1, GEAR_RATIOS.size()) - 1
	var ratio: float = GEAR_RATIOS[index]
	var motor := PEAK_TORQUE * _torque_factor(value) * throttle
	return motor * ratio * FINAL_DRIVE * DRIVE_EFFICIENCY


func is_shifting() -> bool:
	return _shift_timer > 0.0


## Multiplicador de par real de una marcha (relación × grupo final × eficacia).
func torque_multiplier(target_gear: int = gear) -> float:
	var index := clampi(target_gear, 1, GEAR_RATIOS.size()) - 1
	return float(GEAR_RATIOS[index]) * FINAL_DRIVE * DRIVE_EFFICIENCY


func _record_shift(from_gear: int, to_gear: int, before_rpm: float,
		after_rpm: float) -> void:
	shifts.append({
		"from": from_gear, "to": to_gear,
		"rpm_before": before_rpm, "rpm_after": after_rpm,
		"torque_before": torque_multiplier(from_gear),
		"torque_after": torque_multiplier(to_gear),
	})


func reset() -> void:
	gear = 1
	rpm = IDLE_RPM
	wheel_torque = 0.0
	_shift_timer = 0.0
	shifts.clear()
	upshifts = 0
	downshifts = 0
