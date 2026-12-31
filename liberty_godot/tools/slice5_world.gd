extends RefCounted
## Destrucción urbana: hidrante, ventanal y clavos propios, porque el corredor no
## reparte ese atrezo, y un semáforo de los que sí tiene.

const Hydrant := preload("res://scripts/world/hydrant.gd")
const BreakableWindow := preload("res://scripts/world/breakable_window.gd")
const SpikeStrip := preload("res://scripts/world/spike_strip.gd")
const YARD := Vector3(700.0, 1.0, 660.0)


static func _own(tree: SceneTree, script: Script) -> Node3D:
	var node: Node3D = script.new()
	tree.root.add_child(node)
	node.global_position = YARD
	return node


static func run(tree: SceneTree, vehicles: Array, check_cb: Callable) -> void:
	print("[18] Destrucción urbana")
	var hydrant := _own(tree, Hydrant)
	hydrant.take_damage(10.0)
	check_cb.call(hydrant.is_bursting() and hydrant.get_node_or_null("WaterJet") != null,
		"el hidrante revienta en chorro vertical")
	hydrant.queue_free()
	var lights: Array = tree.get_nodes_in_group("traffic_lights")
	check_cb.call(lights.size() >= 6, "hay semáforos en los cruces (%d)" % lights.size())
	if not lights.is_empty():
		lights[0].break_off(Vector3(2.0, 0.0, 0.0))
		check_cb.call(lights[0].is_broken() and not lights[0].freeze,
			"el semáforo cae como cuerpo rígido")
	var window := _own(tree, BreakableWindow)
	window.take_damage(10.0)
	check_cb.call(window.is_broken() and not window.visible, "el ventanal estalla en fragmentos")
	window.queue_free()
	var strip := _own(tree, SpikeStrip)
	strip._on_body_entered(vehicles[1])
	var extras = vehicles[1].get_node_or_null("VehicleExtras")
	check_cb.call(extras != null and extras.blown_count() >= 1, "los clavos revientan una llanta")
	strip.queue_free()
