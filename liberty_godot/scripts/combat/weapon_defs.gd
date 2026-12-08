extends RefCounted
## Definiciones inmutables de todas las armas. El sistema de armas trabaja
## sobre una copia mutable de esta tabla.

const PISTOL := 0
const RIFLE := 1
const ROCKET := 2
const SHOTGUN := 3
const SNIPER := 4
const GRENADE := 5
const MOLOTOV := 6
const GRAVITY := 7

## Radio acústico en metros y clave de amenaza, en el orden de los índices.
const NOISE_RADII: Array[float] = [70.0, 90.0, 160.0, 80.0, 140.0, 160.0, 30.0, 20.0]
const NOISE_KEYS: Array[String] = [
	"pistol", "rifle", "rocket", "shotgun", "sniper", "grenade", "molotov", "gravity",
]

const DEFS: Array[Dictionary] = [
	{  # Pistola
		"name": "Pistola", "damage": 22.0, "range": 50.0, "fire_rate": 0.18,
		"spread": 0.061087, "ammo_max": 120, "ammo_current": 120, "reload_time": 1.5,
		"muzzle_velocity": 120.0, "projectile_type": "bullet", "screen_shake": 0.15,
		"recoil": 0.025, "pellets": 1, "drive_by": true,
		"ads": true, "ads_fov": 55.0, "ads_time": 0.15,
		"ads_spread": 0.010472, "ads_recoil": 0.8,
	},
	{  # Rifle de asalto
		"name": "Rifle Asalto", "damage": 18.0, "range": 100.0, "fire_rate": 0.08,
		"spread": 0.095993, "ammo_max": 180, "ammo_current": 180, "reload_time": 2.2,
		"muzzle_velocity": 220.0, "projectile_type": "bullet", "screen_shake": 0.25,
		"recoil": 0.018, "pellets": 1, "drive_by": true,
		"ads": true, "ads_fov": 50.0, "ads_time": 0.18,
		"ads_spread": 0.006109, "ads_recoil": 1.1,
	},
	{  # Lanzacohetes
		"name": "Lanzacohetes", "damage": 180.0, "range": 150.0, "fire_rate": 1.8,
		"spread": 0.01, "ammo_max": 6, "ammo_current": 6, "reload_time": 3.5,
		"muzzle_velocity": 45.0, "projectile_type": "rocket", "explosion_radius": 6.0,
		"screen_shake": 1.2, "recoil": 0.08, "drive_by": false,
	},
	{  # Escopeta recortada
		"name": "Escopeta recortada", "damage": 13.0, "range": 28.0, "fire_rate": 0.85,
		"spread": 0.130900, "ammo_max": 40, "ammo_current": 40, "reload_time": 2.4,
		"muzzle_velocity": 80.0, "projectile_type": "bullet", "screen_shake": 0.55,
		"recoil": 0.07, "pellets": 8, "impulse": 60.0, "drive_by": true,
		"ads": true, "ads_fov": 56.0, "ads_time": 0.20,
		"ads_spread": 0.073305, "ads_recoil": 2.4,
	},
	{  # Francotirador
		"name": "Francotirador", "damage": 95.0, "range": 300.0, "fire_rate": 1.3,
		"spread": 0.001, "ammo_max": 24, "ammo_current": 24, "reload_time": 2.8,
		"muzzle_velocity": 300.0, "projectile_type": "bullet", "screen_shake": 0.5,
		"recoil": 0.06, "pellets": 1, "drive_by": false, "zoom": 6.0,
	},
	{  # Granada
		"name": "Granada", "damage": 120.0, "range": 60.0, "fire_rate": 1.2,
		"spread": 0.0, "ammo_max": 8, "ammo_current": 8, "reload_time": 2.0,
		"muzzle_velocity": 16.0, "projectile_type": "grenade", "explosion_radius": 7.0,
		"screen_shake": 0.2, "recoil": 0.0, "drive_by": false,
	},
	{  # Cóctel Molotov
		"name": "Molotov", "damage": 30.0, "range": 30.0, "fire_rate": 1.4,
		"spread": 0.0, "ammo_max": 6, "ammo_current": 6, "reload_time": 2.0,
		"muzzle_velocity": 14.0, "projectile_type": "molotov", "explosion_radius": 3.5,
		"screen_shake": 0.2, "recoil": 0.0, "drive_by": false,
	},
	{  # Cañón de Pulso Gravitacional (se desbloquea desde la consola, F1)
		"name": "Pulso Gravitacional", "damage": 0.0, "range": 40.0, "fire_rate": 0.9,
		"spread": 0.0, "ammo_max": 999, "ammo_current": 999, "reload_time": 0.1,
		"muzzle_velocity": 40.0, "projectile_type": "gravity", "explosion_radius": 9.0,
		"screen_shake": 0.6, "recoil": 0.0, "drive_by": false,
	},
]


static func build() -> Array[Dictionary]:
	return DEFS.duplicate(true)


static func count() -> int:
	return DEFS.size()
