extends RefCounted
## Apuntado (ADS): mezcla cadera→mira, FOV objetivo, dispersión efectiva y
## zoom del francotirador. El arma pide; chase_camera.gd es el único que
## escribe camera.fov.

const MouseLook := preload("res://scripts/player/mouse_look.gd")

const RETURN_TIME := 0.15
const ZOOM_MIN := 1.5
const ZOOM_MAX := 14.0
## 4.6 pasos de 1-exp llevan la mezcla al 99 % en el tiempo del arma.
const BLEND_STEPS := 4.6

var blend := 0.0
## Lo fija player_cover.gd: menos de 1 con el arma apoyada en el parapeto.
var cover_mult := 1.0
var _wants := false
var _zoom_weapon := false
var _ads_fov := 68.0
var _rate := 30.0
var _zoom := 1.0


func update(delta: float, data: Dictionary, aim_requested: bool,
		in_vehicle: bool) -> void:
	var wants := aim_requested and not in_vehicle \
		and (bool(data.get("ads", false)) or data.has("zoom"))
	# El zoom arranca al apuntar con el francotirador, también al cambiar de
	# arma sin soltar el botón derecho.
	var zoom_weapon := wants and data.has("zoom")
	if zoom_weapon and not _zoom_weapon:
		_zoom = 2.0
	if not zoom_weapon:
		_zoom = 1.0
	_zoom_weapon = zoom_weapon
	_wants = wants
	var ads := wants and bool(data.get("ads", false))
	var time := float(data.get("ads_time", RETURN_TIME)) if ads else RETURN_TIME
	_rate = BLEND_STEPS / maxf(time, 0.01)
	_ads_fov = float(data.get("ads_fov", 68.0))
	blend = lerpf(blend, 1.0 if ads else 0.0, 1.0 - exp(-_rate * delta))
	if blend < 0.01:
		blend = 0.0
	MouseLook.aiming = ads


## Dispersión del disparo actual: cadera, ADS o mezcla entre ambas.
func effective_spread(data: Dictionary) -> float:
	var hip: float = float(data.get("spread", 0.0))
	if not data.has("ads"):
		return hip * cover_mult
	return lerpf(hip, float(data.get("ads_spread", hip)), blend) * cover_mult


## FOV pedido a la cámara. Con el francotirador, el zoom manda.
func fov_target(base_fov: float) -> float:
	if _zoom > 1.001 and _wants:
		return base_fov / _zoom
	return lerpf(base_fov, _ads_fov, blend)


func fov_rate() -> float:
	return 14.0 if _zoom > 1.001 and _wants else _rate


func adjust_zoom(step: float) -> void:
	if _wants and _zoom > 1.001:
		_zoom = clampf(_zoom + step, ZOOM_MIN, ZOOM_MAX)


## Retroceso: las armas que apuntan suben la cámara con un ángulo fijo; el
## resto conserva el vaivén procedural de siempre.
func apply_recoil(data: Dictionary, rig, camera) -> void:
	if data.has("ads_recoil"):
		if rig != null and rig.has_method("add_recoil"):
			rig.add_recoil(float(data["ads_recoil"]))
		return
	if camera == null:
		return
	var amount: float = float(data["recoil"])
	var shake := randf_range(-amount, amount)
	camera.rotate_x(shake * 0.5)
	camera.rotate_y(shake * 0.3)


func zoom() -> float:
	return _zoom


func is_aiming() -> bool:
	return _wants and blend > 0.5
