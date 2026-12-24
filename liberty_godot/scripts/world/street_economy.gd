extends Node3D
## Economía callejera: dos carritos de perritos calientes y dos cajeros
## automáticos destructibles. Geometría local, sin temporizadores.
const MoneyPickupScene := preload("res://scenes/combat/money_pickup.tscn")
const MxDistrictEconomy := preload("res://scripts/world/mx_district_economy.gd")
const SIDEWALK_Y := 0.18
const SHOT_RANGE := 6.0
const SHOT_DAMAGE := 25.0
const BLAST_RANGE := 8.0
const BILLS_MIN := 4
const BILLS_MAX := 6
const BILL_VALUE_MIN := 20
const BILL_VALUE_MAX := 60
const EFFECT_TIME := 0.7
var _anchor := Vector3.ZERO
var _built := false
var _carts: Array = []
var _atms: Array = []
var _effects: Array = []
var _spawned_bills := 0
var _rng := RandomNumberGenerator.new()
class HotDogCart extends StaticBody3D:
	const RANGE := 2.5
	const PRICE := 10
	const HEAL := 25.0
	func price() -> int: return MxDistrictEconomy.price_at(PRICE, global_position, MxDistrictEconomy.FOOD)
	func _ready() -> void:
		collision_layer = 1
		collision_mask = 0
		for group in [&"interactables", &"food_stands"]: add_to_group(group)
		_build()
	func _build() -> void:
		# El carrito se desplaza: UV de malla para que la textura no resbale.
		var metal := PbrMaterials.metal_uv(1.5)
		var wood := PbrMaterials.wood_uv(1.5)
		var red := metal.duplicate() as StandardMaterial3D
		red.albedo_color = Color(0.80, 0.10, 0.08)
		var yellow := wood.duplicate() as StandardMaterial3D
		yellow.albedo_color = Color(1.0, 0.78, 0.10)
		var rubber := wood.duplicate() as StandardMaterial3D
		rubber.albedo_color = Color(0.06, 0.06, 0.07)
		_box(Vector3(1.4, 0.6, 0.75), Vector3(0.0, 0.62, 0.0), red)
		_box(Vector3(1.5, 0.08, 0.85), Vector3(0.0, 0.96, 0.0), wood)
		for side in [-1.0, 1.0]:
			for end in [-1.0, 1.0]:
				var wheel := _cyl(0.22, 0.12,
					Vector3(side * 0.62, 0.24, end * 0.3), rubber)
				wheel.rotation = Vector3(0.0, 0.0, PI * 0.5)
		_cyl(0.035, 1.6, Vector3(0.0, 1.8, 0.0), metal)
		_cyl(1.1, 0.45, Vector3(0.0, 2.45, 0.0), yellow, 0.02)
		var label := Label3D.new()
		label.text = "HOT DOGS $%d" % price()
		label.font_size = 40
		label.pixel_size = 0.009
		label.modulate = Color(1.0, 0.86, 0.2)
		label.position = Vector3(0.0, 1.28, 0.40)
		add_child(label)
		_solid(Vector3(1.5, 1.15, 0.85), Vector3(0.0, 0.6, 0.0))
	# Distancia 3D (T17): un interior subterráneo bajo el carrito no está a tiro.
	func distance_to(pos: Vector3) -> float: return global_position.distance_to(pos)
	func in_range(player) -> bool: return is_instance_valid(player) and distance_to(player.global_position) <= RANGE
	func get_prompt(player = null) -> String: return "E — Perrito caliente ($%d)" % price() if in_range(player) else ""
	func interact(player = null) -> String:
		if not in_range(player):
			return "Acércate al carrito"
		return "Perrito caliente · -$%d" % price() if buy(player) else "Sin dinero"
	func buy(player) -> bool:
		if player == null or not is_instance_valid(player) \
				or not player.has_method("heal") or not GlobalMoney.spend(price()):
			return false
		player.heal(HEAL)
		return true
	func _box(size: Vector3, pos: Vector3, material: Material) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = material
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.position = pos
		add_child(instance)
	func _cyl(radius: float, height: float, pos: Vector3, material: Material,
			top_radius: float = -1.0) -> MeshInstance3D:
		var mesh := CylinderMesh.new()
		mesh.bottom_radius = radius
		mesh.top_radius = radius if top_radius < 0.0 else top_radius
		mesh.height = height
		mesh.radial_segments = 12
		mesh.material = material
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.position = pos
		add_child(instance)
		return instance
	func _solid(size: Vector3, pos: Vector3) -> void:
		var shape := BoxShape3D.new()
		shape.size = size
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = pos
		add_child(collision)
## Cajero destructible: carcasa verde metálica, pantalla emisiva y 60 de salud.
class CashMachine extends StaticBody3D:
	const HEALTH := 60.0
	var health := HEALTH
	var _destroyed := false
	var _shell: StandardMaterial3D
	var _screen: StandardMaterial3D
	func _ready() -> void:
		collision_layer = 1
		collision_mask = 0
		_build()
	func _build() -> void:
		var frame := PbrMaterials.metal()
		_shell = PbrMaterials.metal().duplicate() as StandardMaterial3D
		_shell.albedo_color = Color(0.12, 0.52, 0.26)
		_screen = _mat(Color(0.05, 0.2, 0.10), 0.15)
		_screen.emission_enabled = true
		_screen.emission = Color(0.25, 1.0, 0.45)
		_screen.emission_energy_multiplier = 2.4
		if DayNight != null:
			DayNight.register_emissive(_screen, 2.4)
		_box(Vector3(1.0, 0.3, 0.75), Vector3(0.0, 0.15, 0.0), frame)
		_box(Vector3(0.98, 1.55, 0.68), Vector3(0.0, 1.05, 0.0), _shell)
		_box(Vector3(0.62, 0.42, 0.05), Vector3(0.0, 1.35, 0.35), _screen)
		_box(Vector3(0.4, 0.06, 0.06), Vector3(0.0, 0.98, 0.36), frame)
		var shape := BoxShape3D.new()
		shape.size = Vector3(1.0, 1.9, 0.75)
		var collision := CollisionShape3D.new()
		collision.shape = shape
		collision.position = Vector3(0.0, 0.95, 0.0)
		add_child(collision)
	## El daño real llega por señales globales y el golpe físico se ignora.
	func take_damage(_amount: float, _impulse: Vector3 = Vector3.ZERO,
			_from_player: bool = false) -> bool:
		return false
	func apply_damage(amount: float) -> bool:
		if _destroyed or amount <= 0.0:
			return false
		health = maxf(health - amount, 0.0)
		if health > 0.0:
			return false
		_destroyed = true
		_shell.albedo_color = Color(0.035, 0.035, 0.04)
		_screen.albedo_color = Color(0.02, 0.02, 0.02)
		_screen.emission_enabled = false
		_screen.emission_energy_multiplier = 0.0
		return true
	func is_destroyed() -> bool: return _destroyed
	func _mat(color: Color, rough: float, metal := 0.0) -> StandardMaterial3D:
		var material := StandardMaterial3D.new()
		material.albedo_color = color
		material.roughness = rough
		material.metallic = metal
		return material
	func _box(size: Vector3, pos: Vector3, material: Material) -> void:
		var mesh := BoxMesh.new()
		mesh.size = size
		mesh.material = material
		var instance := MeshInstance3D.new()
		instance.mesh = mesh
		instance.position = pos
		add_child(instance)
func _init() -> void: add_to_group("street_economy")
## Coloca el módulo en el mundo: la geometría local se mueve con el nodo.
func setup(anchor: Vector3 = Vector3.ZERO) -> void:
	_anchor = anchor
	position = anchor
func _ready() -> void:
	position = _anchor
	_build()
	GlobalSignals.shots_fired.connect(_on_shots_fired)
	GlobalSignals.explosion.connect(_on_explosion)
func _build() -> void:
	if _built:
		return
	_built = true
	_rng.seed = 20261206
	var cart_spots: Array[Vector3] = [
		Vector3(25.0, SIDEWALK_Y, 21.0), Vector3(-75.0, SIDEWALK_Y, 21.0)]
	for i in cart_spots.size():
		var cart := HotDogCart.new()
		cart.name = "HotDogCart%d" % (i + 1)
		cart.position = cart_spots[i]
		add_child(cart)
		_carts.append(cart)
	# Pantallas hacia -X y +X, mirando a la calle.
	var atm_spots := [
		[Vector3(44.0, SIDEWALK_Y, 8.0), -PI * 0.5],
		[Vector3(-44.0, SIDEWALK_Y, -8.0), PI * 0.5]]
	for i in atm_spots.size():
		var atm := CashMachine.new()
		atm.name = "ATM%d" % (i + 1)
		atm.position = atm_spots[i][0]
		atm.rotation = Vector3(0.0, atm_spots[i][1], 0.0)
		add_child(atm)
		_atms.append(atm)
func _process(delta: float) -> void:
	for entry in _effects.duplicate():
		var node = entry["node"]
		if not is_instance_valid(node):
			_effects.erase(entry)
			continue
		entry["life"] -= delta
		if entry["life"] <= 0.0:
			node.queue_free()
			_effects.erase(entry)
			continue
		var t := clampf(1.0 - float(entry["life"]) / EFFECT_TIME, 0.0, 1.0)
		node.scale = Vector3.ONE * (1.0 + t * 3.0)
		var light = entry["light"]
		if is_instance_valid(light):
			light.light_energy = 6.0 * (1.0 - t)
func _on_shots_fired(pos: Vector3, _weapon_type: int) -> void:
	for atm in _live_atms():
		if atm.global_position.distance_to(pos) <= SHOT_RANGE:
			_hit_atm(atm, SHOT_DAMAGE)
func _on_explosion(pos: Vector3, _radius: float, damage: float) -> void:
	for atm in _live_atms():
		if atm.global_position.distance_to(pos) <= BLAST_RANGE:
			_hit_atm(atm, maxf(damage, 0.0))
func _live_atms() -> Array: return _atms.filter(func(a): return is_instance_valid(a) and not a.is_destroyed())
## Aplica daño a un cajero propio. Devuelve true si queda destruido.
func _hit_atm(atm, damage: float) -> bool:
	if not is_instance_valid(atm) or not _atms.has(atm) or atm.is_destroyed():
		return false
	if not atm.apply_damage(damage):
		return false
	_spawn_boom(atm.global_position + Vector3.UP)
	for _i in _rng.randi_range(BILLS_MIN, BILLS_MAX):
		var pickup := MoneyPickupScene.instantiate()
		pickup.initialize(MxDistrictEconomy.price_at(_rng.randi_range(BILL_VALUE_MIN, BILL_VALUE_MAX), atm.global_position))
		pickup.position = atm.position + Vector3(_rng.randf_range(-1.4, 1.4),
			0.25, _rng.randf_range(-1.4, 1.4))
		add_child(pickup)
		_spawned_bills += 1
	WantedManager.set_stars(mini(6, WantedManager.stars + 2))
	return true
## Explosión solo visual: esferas incandescentes que crecen y una luz que se
## apaga. Se libera sola, sin explosión física real ni timers.
func _spawn_boom(center: Vector3) -> void:
	var effect := Node3D.new()
	effect.position = center
	add_child(effect)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 0.55, 0.12)
	material.emission_enabled = true
	material.emission = Color(1.0, 0.45, 0.08)
	material.emission_energy_multiplier = 6.0
	var mesh := SphereMesh.new()
	mesh.radius = 0.5
	mesh.height = 1.0
	mesh.material = material
	for _i in 3:
		var sphere := MeshInstance3D.new()
		sphere.mesh = mesh
		sphere.position = Vector3(_rng.randf_range(-0.4, 0.4),
			_rng.randf_range(-0.2, 0.5), _rng.randf_range(-0.4, 0.4))
		effect.add_child(sphere)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.5, 0.15)
	light.light_energy = 6.0
	light.omni_range = 10.0
	effect.add_child(light)
	_effects.append({"node": effect, "life": EFFECT_TIME, "light": light})
func carts() -> Array: return _carts.filter(func(cart): return is_instance_valid(cart))
func prices() -> Dictionary: return {"hotdog": _carts[0].price()}
## Carrito más cercano a `pos` a 2.5 m o menos, por nombre.
func nearest_cart(pos: Vector3) -> String:
	var cart = _nearest_cart_node(pos, HotDogCart.RANGE)
	return "" if cart == null else str(cart.name)
func hotdog_prompt(player) -> String:
	if not is_instance_valid(player): return ""
	var cart = _nearest_cart_node(player.global_position, HotDogCart.RANGE)
	return "" if cart == null else cart.get_prompt(player)
## Compra en el carrito más cercano (sin límite de distancia para pruebas).
func buy_hotdog(player) -> bool:
	if player == null or not is_instance_valid(player) \
			or not player.has_method("heal"):
		return false
	var cart = _nearest_cart_node(player.global_position, INF)
	return cart != null and cart.buy(player)
func atms() -> Array: return _atms.filter(func(atm): return is_instance_valid(atm))
func atm_health(atm) -> float: return float(atm.health) if is_instance_valid(atm) and _atms.has(atm) else 0.0
## Un cajero de fuera del núcleo: responde a los disparos hasta que sale del árbol.
func adopt_atm(atm) -> void:
	_atms.append(atm)
	atm.tree_exiting.connect(func() -> void: _atms.erase(atm))
## Daño letal inmediato (pruebas): true si el cajero queda destruido.
func smash(atm) -> bool: return _hit_atm(atm, 9999.0)
func spawned_bills() -> int: return _spawned_bills
func _nearest_cart_node(pos: Vector3, max_distance: float):
	var best = null
	var best_distance := max_distance
	for cart in _carts:
		if is_instance_valid(cart):
			var distance: float = cart.distance_to(pos)
			if distance <= best_distance:
				best_distance = distance
				best = cart
	return best
