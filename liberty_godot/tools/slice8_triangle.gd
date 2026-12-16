extends RefCounted
## Rebanada 8, pasos [41i]–[41o]: The Triangle masterizado. Módulos ≤ 300 líneas,
## sueño por distancia, cuatro zonas sin sombras ni cápsulas, reparto con el rig,
## refugio con estrellas (enfunda y la policía espera fuera), presupuesto de CPU
## del reparto y pelea dentro (huida, guardias, búsqueda y dos agentes).

const Cast := preload("res://scripts/world/the_triangle_cast.gd")
const Interact := preload("res://scripts/world/the_triangle_interact.gd")
const ThreatRules := preload("res://scripts/police/threat_rules.gd")
const WeaponDefs := preload("res://scripts/combat/weapon_defs.gd")
const WeaponSlots := preload("res://scripts/combat/weapon_slots.gd")
const CLUB_SCENE := "res://scenes/interior/nightclub.tscn"
const CLUB_POS := Vector3(0.0, -300.0, 0.0)
const MODULES: Array[String] = ["res://scripts/world/the_triangle_zone.gd",
	"res://scripts/world/the_triangle_layout.gd", "res://scripts/world/the_triangle_cast.gd"]
const BUDGET_USEC := 500.0

var _tree: SceneTree = null; var _district: Node = null; var _player = null; var _ws = null
var _check: Callable = Callable(); var _wanted: Node = null; var _club: Node3D = null
var _zone: Node = null; var _cast: Node3D = null; var _layout: Node3D = null
var _home := Vector3.ZERO; var _slot := WeaponSlots.UNARMED; var _anim_pos := 0.0
var _interact: Node = null; var _cash := 0; var _money: Node = null


func setup(tree: SceneTree, district: Node, player, check_cb: Callable) -> void:
	_tree = tree; _district = district; _player = player; _check = check_cb
	_wanted = tree.root.get_node_or_null("WantedManager")
	_money = tree.root.get_node_or_null("GlobalMoney")
	if _player != null:
		_ws = _player.get_node_or_null("WeaponSystem")


func steps() -> Array:
	return [[spawn_step, 0.2], [build_step, 0.0], [cast_step, 0.0], [enter_step, 0.4],
		[refuge_step, 0.2], [bar_step, 0.0], [private_step, 0.0], [budget_step, 0.25],
		[block_step, 0.3], [brawl_step, 0.3], [exit_step, 0.0]]


func spawn_step() -> void:
	print("[41i] The Triangle: módulos dedicados ≤ 300 líneas y dormido lejos del jugador")
	for path in MODULES:
		var file := FileAccess.open(path, FileAccess.READ)
		var lines := file.get_as_text().split("\n").size() if file != null else 9999
		_check.call(lines <= 301, "%s existe y tiene ≤ 300 líneas (%d)" % [path.get_file(), lines - 1])
	var scene: PackedScene = load(CLUB_SCENE)
	_club = scene.instantiate() as Node3D
	_tree.root.add_child(_club)
	_club.global_position = CLUB_POS
	_club.setup(_player)
	_zone = _club.get_node_or_null("TheTriangleZone")
	_cast = _club.get_node_or_null("TheTriangleCast") as Node3D
	_layout = _club.get_node_or_null("TheTriangleLayout") as Node3D
	_home = _player.global_position if _player != null else Vector3.ZERO
	_slot = _ws.current_slot() if _ws != null else WeaponSlots.UNARMED


func build_step() -> void:
	if _zone == null or _cast == null or _layout == null:
		_check.call(false, "el club monta zona, reparto y decorado")
		_club.free(); _club = null
		return
	_check.call(not _zone.is_awake() and not _cast.visible and not _layout.visible
		and not _cast.is_processing(), "lejos del jugador todo duerme (sin dibujar ni procesar)")
	print("[41j] Cuatro zonas: acceso, barra, pista con cabina de DJ y privados")
	var zones := true
	for zone_name in ["Access", "Bar", "DanceFloor", "Privates"]:
		zones = zones and _layout.zone(zone_name) != null
	_check.call(zones and _layout.zone("DanceFloor").get_node_or_null("DJDesk") != null,
		"existen las cuatro zonas y la cabina del DJ")
	_check.call(_layout.bottle_count() >= 30 and _layout.glass_count() >= 8,
		"botellas (%d) y vasos (%d) instanciados en MultiMesh" % [_layout.bottle_count(), _layout.glass_count()])
	var shadows := 0; var lights := 0
	for light in _club.find_children("*", "Light3D", true, false):
		lights += 1
		shadows += 1 if (light as Light3D).shadow_enabled else 0
	_check.call(lights > 0 and shadows == 0, "ninguna de las %d luces del club proyecta sombra" % lights)
	_check.call(_capsules(_club) == 0, "no queda ningún NPC cápsula dentro del club")
	var tacon := _tree.get_first_node_in_group("club_security") as Node
	_check.call(tacon != null and tacon.guard_count() == 2 and _capsules(tacon) == 0
		and tacon.find_child("Skeleton3D", true, false) != null,
		"los guardias de la puerta usan el rig humanoide")


func cast_step() -> void:
	print("[41k] Reparto con el rig: bailarinas, DJ, guardias y clientes")
	_check.call(_cast.role_count(Cast.Role.STAGE) == 3 and _cast.role_count(Cast.Role.PRIVATE) == 1
		and _cast.role_count(Cast.Role.FLOOR) >= 4 and _cast.role_count(Cast.Role.DJ) == 1
		and _cast.role_count(Cast.Role.GUARD) == 2 and _cast.role_count(Cast.Role.CLIENT) >= 5,
		"roles completos (%d NPC)" % _cast.npc_count())
	var rigged := true
	for i in _cast.npc_count():
		rigged = rigged and _cast.npc(i).find_child("Skeleton3D", true, false) != null
	_check.call(rigged and _club.get_stage().dancer_count() == 3,
		"todos llevan esqueleto y el escenario adopta tres bailarinas")
	var shared := true
	for i in range(1, 3):
		var body_a := _cast.npc(0).get_meta("body") as MeshInstance3D
		var body_b := _cast.npc(i).get_meta("body") as MeshInstance3D
		shared = shared and body_a.get_surface_override_material(0) == body_b.get_surface_override_material(0)
	_check.call(shared, "las bailarinas comparten un único material de rol")
	if _wanted != null:
		_wanted.set_stars(2)
	if _ws != null:
		_ws.select_slot(WeaponDefs.PISTOL)
	_player.global_position = _club.global_position + Vector3(0.0, 1.2, 10.0)


func enter_step() -> void:
	print("[41l] Regla de acceso: se entra con estrellas, enfundado, y la policía espera fuera")
	_zone._process(0.0)  # el runner avanza en pasos de física; un tick de zona garantizado
	_check.call(_zone.is_awake() and _cast.visible and _layout.visible, "al entrar el local despierta")
	_check.call(_ws != null and _ws.current_slot() == WeaponSlots.UNARMED, "al cruzar la puerta se enfunda (UNARMED)")
	_check.call(_wanted != null and _wanted.stars == 2 and not _zone.in_brawl(),
		"entrar con estrellas no provoca a nadie (%d★)" % (_wanted.stars if _wanted else -1))
	_anim_pos = _cast.anim(1).current_animation_position


func refuge_step() -> void:
	if _wanted == null:
		return
	_wanted.saw(_player.global_position, _wanted.current_signature())
	var refuge: Vector3 = _zone.refuge_point()
	_check.call(_wanted.in_refuge() and _wanted.recognized()
		and _wanted.search_center().distance_to(refuge) < 0.1
		and refuge.distance_to(_club.global_position) > 100.0,
		"la búsqueda se ancla al perímetro frente a la puerta, no dentro")
	_check.call(_zone.police_inside() == 0, "ningún agente entra al local")


func budget_step() -> void:
	print("[41m] Animación ligera y presupuesto de CPU del reparto")
	var moved := absf(_cast.anim(1).current_animation_position - _anim_pos)
	_check.call(moved > 0.01 and _cast.anim(1).current_animation == "rig/Dance",
		"las bailarinas avanzan su ciclo de baile (%.2f s)" % moved)
	var start := Time.get_ticks_usec()
	for _i in 60:
		_cast._process(1.0 / 75.0)
	var average := float(Time.get_ticks_usec() - start) / 60.0
	_check.call(average < BUDGET_USEC, "el reparto cuesta %.0f µs por cuadro (< %.0f)" % [average, BUDGET_USEC])


func bar_step() -> void:
	print("[41p] Barra desarmado: bebida de $25 (+25 HP), gesto de 1,4 s y enfriamiento de 4 s")
	_interact = _club.get_node_or_null("TheTriangleInteract")
	var file := FileAccess.open("res://scripts/world/the_triangle_interact.gd", FileAccess.READ)
	var lines := file.get_as_text().split("\n").size() - 1 if file != null else 9999
	_check.call(_interact != null and lines <= 220, "the_triangle_interact.gd existe con ≤ 220 líneas (%d)" % lines)
	if _interact == null:
		return
	_cash = _money.money
	_money.money = 60
	_player.health = 50.0
	_check.call(_interact.station(Interact.BAR) == "bar" and _interact.prompt() == Interact.PROMPT_DRINK,
		"en la barra aparece «%s»" % _interact.prompt())
	var bartender: AnimationPlayer = _interact.get("_bartender_anim")
	_check.call(_interact.order_drink() and _player.health == 75.0 and _money.money == 35,
		"la bebida cura +25 HP (%d) y cobra $25 ($%d)" % [roundi(_player.health), _money.money])
	_check.call(_interact.is_serving() and _interact.glass().visible and bartender != null
		and bartender.current_animation == Interact.SERVE_CLIP, "el camarero sirve con el vaso cacheado")
	_check.call(not _interact.order_drink() and _player.health == 75.0 and _money.money == 35,
		"el enfriamiento de 4 s bloquea una segunda bebida")
	_interact._process(Interact.COOLDOWN + 0.1)
	_check.call(not _interact.is_serving() and not _interact.glass().visible
		and _interact.cooldown_left() == 0.0, "al terminar el gesto el vaso se guarda")
	_money.money = 0
	_interact.station(Interact.BAR)
	_check.call(_interact.prompt() == Interact.PROMPT_WATER and _interact.order_drink()
		and _player.health == 100.0 and _money.money == 0, "sin saldo el agua es gratis y también cura")
	_interact._process(Interact.COOLDOWN + 0.1)


func private_step() -> void:
	print("[41q] Privado desarmado: asiento de $100, cámara ambiental y búsqueda 25 % más rápida")
	if _interact == null or _wanted == null:
		return
	_money.money = 150
	var spot: Vector3 = _player.global_position
	var camera := _tree.root.get_viewport().get_camera_3d()
	_check.call(_interact.station(Interact.PRIVATE) == "private" and _interact.toggle_private()
		and _interact.is_seated() and not _player.active and _money.money == 50,
		"E sienta al jugador en el privado y cobra $100")
	_check.call(_interact.private_camera() != null
		and _tree.root.get_viewport().get_camera_3d() == _interact.private_camera()
		and _cast.is_partying(), "cámara ambiental del privado con la rutina del reparto")
	var before: float = _wanted.threat
	_wanted._process(1.0)
	var seated_drop: float = before - _wanted.threat
	var normal_drop: float = before - ThreatRules.decay(before, 1.0)
	_check.call(seated_drop > 0.0 and absf(seated_drop - (before - ThreatRules.decay(before, 1.25))) < 0.001
		and seated_drop > normal_drop * 1.2, "sentado la búsqueda decae un 25 %% más rápido (%.3f frente a %.3f)"
		% [seated_drop, normal_drop])
	_check.call(_interact.station(Interact.PRIVATE) == "private" and _interact.toggle_private()
		and not _interact.is_seated() and _player.active and _player.global_position.distance_to(spot) < 0.01
		and _tree.root.get_viewport().get_camera_3d() == camera, "E le levanta limpio en su sitio y con su cámara")
	before = _wanted.threat
	_wanted._process(1.0)
	_check.call(_wanted.threat == before and _wanted.in_refuge(), "de pie en el club la búsqueda queda congelada")
	_wanted.set_stars(2)


func block_step() -> void:
	print("[41r] Sacar un arma apaga barra y privados y corta la fiesta")
	if _interact == null or _ws == null:
		_zone.trigger_brawl()
		return
	_ws.select_slot(WeaponDefs.PISTOL)
	_check.call(_interact.station(Interact.BAR) == "" and _interact.station(Interact.PRIVATE) == ""
		and not _interact.order_drink() and not _interact.sit_private(), "armado no hay barra ni privado")
	_ws.select_slot(WeaponSlots.UNARMED)
	_money.money = 100
	_check.call(_interact.sit_private(), "desarmado vuelve a poder sentarse")
	_ws.select_slot(WeaponDefs.PISTOL)
	_interact._process(0.1)
	_check.call(not _interact.is_seated() and _player.active and _zone.in_brawl() and not _interact.can_use(),
		"al desenfundar sentado se levanta y estalla la pelea")
	_ws.select_slot(WeaponSlots.UNARMED)
	_check.call(_interact.station(Interact.BAR) == "" and not _interact.order_drink(),
		"con la fiesta cortada la barra deja de atender")
	_money.money = _cash
	print("[41n] Pelea dentro: se corta la fiesta y reaccionan guardias y policía")


func brawl_step() -> void:
	var hostile := 0
	for i in _cast.npc_count():
		hostile += 1 if _cast.get("_states")[i] == Cast.State.HOSTILE else 0
	var interactions = _club.get_node_or_null("ClubInteractions")
	_check.call(_zone.in_brawl() and not _cast.is_partying() and _cast.fleeing_count() > 0,
		"la fiesta se corta y huyen los clientes (%d)" % _cast.fleeing_count())
	_check.call(hostile == 2 and interactions != null and bool(interactions.get("_hostile")),
		"los guardias del local se vuelven hostiles")
	_check.call(_wanted != null and not _wanted.in_refuge() and _wanted.stars >= 3,
		"se pierde el refugio y sube la búsqueda (%d★)" % (_wanted.stars if _wanted else -1))
	_check.call(_zone.police_inside() == 2, "entran dos agentes (%d)" % _zone.police_inside())
	_player.global_position = _home


func exit_step() -> void:
	print("[41o] Al salir el local vuelve a dormir y se rehace la fiesta")
	_zone._process(0.0)
	_check.call(not _zone.is_awake() and not _cast.visible and _zone.police_inside() == 0
		and _cast.is_partying() and (_wanted == null or not _wanted.in_refuge()),
		"lejos duerme, retira a la policía de dentro y rehace la fiesta")
	_club.free(); _club = null
	var tacon := _tree.get_first_node_in_group("club_security") as Node
	if tacon != null:
		tacon.calm()
	if _wanted != null:
		_wanted.clear_wanted()
	if _ws != null:
		_ws.select_slot(_slot)
	_player.health = 100.0


func _capsules(root: Node) -> int:
	var count := 0
	for node in root.find_children("*", "MeshInstance3D", true, false):
		if (node as MeshInstance3D).mesh is CapsuleMesh:
			count += 1
	return count
