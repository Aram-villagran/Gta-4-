extends Node3D
## Deshuesadero de Industrial: compra los coches de la calle. El jugador entra
## conduciendo, pulsa E, cobra según arquetipo, daño y placa, y el coche desaparece
## cuando ya se ha bajado. No admite el coche propio, patrullas ni emergencias.

const MxFleetIdentity := preload("res://scripts/vehicle/mx_fleet_identity.gd")
const MxDistrictEconomy := preload("res://scripts/world/mx_district_economy.gd")
const TrafficRespawn := preload("res://scripts/traffic/traffic_respawn.gd")
const Props := preload("res://scripts/world/street_race_props.gd")

const RANGE := 7.0
const RECEIPT_MS := 5000
const AMBER := Color(1.0, 0.58, 0.16)

var _receipt := ""
var _receipt_until := 0


func setup(anchor: Vector3) -> void:
	position = anchor


func _ready() -> void:
	add_to_group(&"interactables")
	var neon := Props.neon_material(AMBER, 2.6)
	# Pintura en el suelo y pórtico hacia la calle oeste: nada de esto colisiona.
	for side: float in [-1.0, 1.0]:
		Props.add_box(self, "BayLine%d" % int(side), Vector3(8.0, 0.02, 0.18),
			Vector3(0.0, 0.02, side * 2.4), neon)
		Props.add_box(self, "GatePost%d" % int(side), Vector3(0.25, 4.4, 0.25),
			Vector3(-6.5, 2.2, side * 3.4), neon)
	Props.add_box(self, "GateBeam", Vector3(0.25, 0.25, 7.05), Vector3(-6.5, 4.4, 0.0), neon)
	Props.add_label(self, "DESHUESADERO", Vector3(-6.5, 5.3, 0.0), 72, AMBER)
	Props.add_neon_light(self, Vector3(-2.0, 4.0, 0.0), AMBER, 3.0, 14.0)


## Aviso del HUD. El precio que anuncia es el que paga interact().
func get_prompt(player = null) -> String:
	if player == null or player.global_position.distance_to(global_position) > RANGE:
		return ""
	var car = _driven()
	if car == null:
		return _receipt if Time.get_ticks_msec() < _receipt_until \
			else "Deshuesadero — trae un coche de la calle y te lo compran"
	if not _buys(car):
		return "El deshuesadero solo compra coches de la calle"
	return "E — Entregar %s por $%d%s" % [MxFleetIdentity.label_of(car), payout(car),
		" (placa caliente)" if WantedManager.stars > 0 else ""]


## Con un coche que se puede vender, E lo entrega en vez de solo bajarse.
func requires_vehicle() -> bool:
	var car = _driven()
	return car != null and _buys(car)


func payout(car) -> int:
	var health = car.get_node(^"VehicleHealth")
	return MxDistrictEconomy.chop_payout(MxFleetIdentity.archetype_of(car.vehicle_class),
		health.health / health.max_health, WantedManager.stars > 0)


func interact(player = null) -> String:
	var car = _driven()
	if car == null or not _buys(car):
		return ""
	_receipt = "Cobras $%d por el %s" % [payout(car), MxFleetIdentity.label_of(car)]
	_receipt_until = Time.get_ticks_msec() + RECEIPT_MS
	GlobalMoney.add(payout(car))
	SfxManager.play_money(global_position)
	# GameManager monta Slice7World, así que siempre es el abuelo de este módulo.
	get_node(^"../..").call(&"_exit_vehicle")
	# Chatarra desde ya: nadie puede volver a subirse ni venderlo otra vez.
	car.add_to_group(&"wrecks")
	_haul_away(car, player)
	return _receipt


## La bajada animada sigue usando el coche: se retira al terminar.
func _haul_away(car, player) -> void:
	while is_instance_valid(player) and player.is_boarding():
		await get_tree().physics_frame
	if is_instance_valid(car):
		TrafficRespawn.retire(car)


func _driven():
	return get_tree().get_first_node_in_group(&"player_vehicle")


## Solo el tráfico civil lleva la meta de barrio: ni el sedán propio, ni patrullas,
## ambulancias, rivales de carrera o coches de la consola.
func _buys(car) -> bool:
	return car.has_meta(&"neighborhood")
