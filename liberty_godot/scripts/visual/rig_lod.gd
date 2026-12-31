extends RefCounted
## LOD del rig visual (Fase 5D): a los cortes de distancia de 2C (sim_levels.gd)
## se suma la cámara. Un rig fuera de cámara, a más de CERCA m del jugador y sin
## acción en curso pasa a INTERVAL: su AnimationTree deja de avanzar.
## La vista se infla MARGEN rad para que un giro de cámara no descubra un rig
## congelado, y un rig parado por la cámara se repasa cada REPASO s en lugar de
## cada PERIODO. El AnimationTree sigue activo: solo deja de avanzar, así que al
## volver retoma su fase sin rehacer cachés.

const CERCA := 8.0
## Visual va en el centro de la cápsula (0,9 m sobre los pies): +0,4 m es el pecho.
const ALTURA := 0.4
## ~25°: entre repasos (0,1 s) la cámara tendría que girar más de 250°/s
## para enseñar un rig congelado.
const MARGEN := 0.44
const PERIODO := 0.5
const REPASO := 0.1
## Metros a partir de los que la sombra de una persona no se distingue, y hasta los
## que se dibujan ojos y cejas.
const SOMBRA := 40.0
const CARA := 15.0
const RASGOS: Array[StringName] = [&"Eyes", &"Eyebrows"]

## Interruptor para las sondas A/B; en juego siempre true.
static var activo := true


## Nivel del rig según distancia al jugador, acción en curso y cámara.
static func nivel(rig: Node3D, distancia: float, sin_accion: bool) -> int:
	var base := SimLevels.FULL if distancia <= SimLevels.RANGO_COMPLETO else \
		(SimLevels.SIMPLIFIED if distancia <= SimLevels.RANGO_SIMPLIFICADO else SimLevels.INTERVAL)
	if base >= SimLevels.INTERVAL or not activo or distancia <= CERCA or not sin_accion:
		return base
	var cam := rig.get_viewport().get_camera_3d() if rig.is_inside_tree() else null
	return base if a_la_vista(cam, rig.global_position + Vector3.UP * ALTURA) else SimLevels.INTERVAL


## Valor con que reempieza el contador de repaso (que salta a los PERIODO s):
## un rig parado por la cámara se repasa a los REPASO s para que vuelva a
## animarse en cuanto entra en la vista; uno parado por distancia, a los PERIODO s.
static func arranque(nivel_actual: int, distancia: float) -> float:
	var por_camara := nivel_actual >= SimLevels.INTERVAL and distancia <= SimLevels.RANGO_SIMPLIFICADO
	return PERIODO - REPASO if por_camara else 0.0


## Sombra solo de cerca, y nunca la de ojos y cejas, que además no se dibujan lejos.
static func sombra(rig: Node3D, distancia: float) -> void:
	var cerca := distancia < SOMBRA
	if rig.get_meta(&"con_sombra", not cerca) == cerca:
		return
	rig.set_meta(&"con_sombra", cerca)
	for malla: MeshInstance3D in rig.find_children("*", "MeshInstance3D", true, false):
		var rasgo := malla.name in RASGOS
		malla.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cerca and not rasgo \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if rasgo:
			malla.visibility_range_end = CARA


## ¿El punto cae en la vista inflada? Sin cámara se asume visible, igual que
## SimLevels.is_visible. En perspectiva se usa el cono que envuelve el
## frustum (por su diagonal) abierto MARGEN rad más.
static func a_la_vista(cam: Camera3D, punto: Vector3) -> bool:
	if cam == null or not is_instance_valid(cam):
		return true
	if cam.projection != Camera3D.PROJECTION_PERSPECTIVE:
		return cam.is_position_in_frustum(punto)
	var hacia := punto - cam.global_position
	var largo := hacia.length()
	if largo < 0.001:
		return true
	var tamano := cam.get_viewport().get_visible_rect().size
	var aspecto := tamano.x / maxf(tamano.y, 1.0)
	# fov es vertical con KEEP_HEIGHT y horizontal con KEEP_WIDTH.
	var otro := aspecto if cam.keep_aspect == Camera3D.KEEP_HEIGHT else 1.0 / maxf(aspecto, 0.001)
	var semi := atan(tan(deg_to_rad(cam.fov) * 0.5) * sqrt(1.0 + otro * otro)) + MARGEN
	var frente := -cam.global_transform.basis.z
	return frente.dot(hacia / largo) >= cos(minf(semi, PI))
