extends RefCounted
## Comprobaciones de destrucción urbana de la Rebanada 5: hidrantes, semáforos,
## ventanales y tiras de clavos. Se invocan desde tools/slice5_checks.gd.

static func run(tree: SceneTree, vehicles: Array, check_cb: Callable) -> void:
	print("[18] Destrucción urbana")
	var hydrants: Array = tree.get_nodes_in_group("hydrants")
	check_cb.call(hydrants.size() >= 8, "hay hidrantes en el distrito (%d)" % hydrants.size())
	var hydrant = null
	for h in hydrants:
		if not h._burst:
			hydrant = h
			break
	check_cb.call(hydrant != null, "al menos un hidrante sigue intacto")
	if hydrant != null:
		hydrant.take_damage(10.0)
		check_cb.call(hydrant.is_bursting() \
			and hydrant.get_node_or_null("WaterJet") != null,
			"el hidrante revienta en chorro vertical")
	var lights: Array = tree.get_nodes_in_group("traffic_lights")
	check_cb.call(lights.size() >= 6, "hay semáforos en los cruces (%d)" % lights.size())
	if not lights.is_empty():
		lights[0].break_off(Vector3(2.0, 0.0, 0.0))
		check_cb.call(lights[0].is_broken() and not lights[0].freeze,
			"el semáforo cae como cuerpo rígido")
	var windows: Array = tree.get_nodes_in_group("breakable_windows")
	check_cb.call(windows.size() >= 10, "hay ventanales rompibles (%d)" % windows.size())
	if not windows.is_empty():
		windows[0].smash()
		check_cb.call(windows[0].is_broken() and not windows[0].visible,
			"el ventanal estalla en fragmentos")
	var strips: Array = tree.get_nodes_in_group("spike_strips")
	check_cb.call(strips.size() >= 3, "hay tiras de clavos en la calle")
	if not strips.is_empty() and vehicles.size() > 1:
		strips[0]._on_body_entered(vehicles[1])
		var extras = vehicles[1].get_node_or_null("VehicleExtras")
		check_cb.call(extras != null and extras.blown_count() >= 1,
			"los clavos revientan una llanta")
