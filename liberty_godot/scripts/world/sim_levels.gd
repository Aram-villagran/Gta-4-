class_name SimLevels
extends RefCounted
## Modelo puro de niveles de simulación para tráfico y peatones.
## Clasifica cada entidad por distancia al jugador, visibilidad en la cámara y
## pertenencia a un chunk activo del streaming. No toca nodos ni escena: es la
## tabla de decisión que consume sim_director.gd y que las pruebas consultan.
##
## Los cortes encajan con el reciclado de los scripts congelados: los peatones
## se reciclan a 160 m (nunca llegan a DATA) y los vehículos a 180 m, de modo
## que DATA cubre justo la franja 160-180 m antes de desaparecer.

## Niveles, de más a menos fidelidad.
const FULL := 0
const SIMPLIFIED := 1
const INTERVAL := 2
const DATA := 3
const OUT := 4

## Cortes de distancia en metros.
const RANGO_COMPLETO := 40.0
const RANGO_SIMPLIFICADO := 80.0
const RANGO_INTERVALO := 160.0


## Nivel que corresponde a una entidad.
## - Fuera de un chunk activo no se simula ni se dibuja: OUT.
## - Cerca y a la vista (≤ 40 m): física y mirada completas.
## - Hasta 80 m, o cerca pero fuera de cámara: simplificada.
## - Hasta 160 m: integración cinemática a intervalos.
## - Más lejos (160-180 m): solo datos hasta que el reciclado la retire.
static func level_for(distance: float, visible: bool, in_active_chunk: bool) -> int:
	if not in_active_chunk:
		return OUT
	if distance <= RANGO_COMPLETO and visible:
		return FULL
	if distance <= RANGO_SIMPLIFICADO:
		return SIMPLIFIED
	if distance <= RANGO_INTERVALO:
		return INTERVAL
	return DATA


## Cada cuántos segundos hay que integrar a mano una entidad del nivel dado.
## Los niveles con física propia no necesitan integración (0.0).
static func interval_for(level: int) -> float:
	match level:
		FULL, SIMPLIFIED:
			return 0.0
		INTERVAL:
			return 0.25
		DATA:
			return 0.5
		_:
			return 1.0


## ¿El punto cae dentro del frustum de la cámara? Sin cámara se asume visible:
## mejor mantener simulación de más que esconder algo que el jugador ve.
static func is_visible(camera: Camera3D, position3: Vector3) -> bool:
	if camera == null or not is_instance_valid(camera):
		return true
	return camera.is_position_in_frustum(position3)


## Nombre legible del nivel para el HUD y los registros de la sonda.
static func hud_name(level: int) -> String:
	match level:
		FULL:
			return "completa"
		SIMPLIFIED:
			return "simplificada"
		INTERVAL:
			return "a intervalos"
		DATA:
			return "solo datos"
		_:
			return "fuera"
