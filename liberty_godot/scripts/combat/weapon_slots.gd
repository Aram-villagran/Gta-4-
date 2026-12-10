extends RefCounted
## Ranuras del jugador. La primera es UNARMED (manos libres, el estado con el
## que empieza) y después cada arma en el orden de WeaponDefs. Las teclas 1-9
## eligen ranura y la rueda del ratón recorre las disponibles.

const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")

const UNARMED := -1
## Ninguna tecla de ranura pulsada.
const NONE := -2
const KEYS: Array[int] = [
	KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9,
]
const SLOTS: Array[int] = [
	UNARMED, WeaponDefs.PISTOL, WeaponDefs.RIFLE, WeaponDefs.ROCKET,
	WeaponDefs.SHOTGUN, WeaponDefs.SNIPER, WeaponDefs.GRENADE,
	WeaponDefs.MOLOTOV, WeaponDefs.GRAVITY,
]


## Ranura de la tecla numérica pulsada, o NONE. Sin asignaciones: se llama
## en cada cuadro desde el sistema de armas.
static func pressed_slot() -> int:
	for i in KEYS.size():
		if Input.is_key_pressed(KEYS[i]):
			return SLOTS[i]
	return NONE


## Siguiente ranura disponible desde current en la dirección step (+1 o -1),
## con vuelta. El pulso solo cuenta si ya está desbloqueado.
static func cycle(current: int, step: int, gravity_unlocked: bool) -> int:
	var index := maxi(SLOTS.find(current), 0)
	for _attempt in SLOTS.size():
		index = posmod(index + step, SLOTS.size())
		if SLOTS[index] != WeaponDefs.GRAVITY or gravity_unlocked:
			return SLOTS[index]
	return current
