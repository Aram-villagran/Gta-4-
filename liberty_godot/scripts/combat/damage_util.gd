extends RefCounted
## Enrutador de daño compartido: dirige el golpe al nodo correcto dentro del
## collider (los vehículos guardan su salud en el hijo VehicleHealth).


static func apply(collider: Object, amount: float, impulse: Vector3,
		from_player: bool = false) -> bool:
	if collider == null or not is_instance_valid(collider):
		return false

	var handled := false

	# Vehículos: el estado de salud vive en el nodo hijo VehicleHealth.
	var health_node: Node = null
	if collider is Node:
		health_node = (collider as Node).get_node_or_null("VehicleHealth")
	if health_node != null and health_node.has_method("take_damage"):
		health_node.take_damage(amount, impulse, from_player)
		handled = true

	# El propio cuerpo puede reaccionar (pánico del tráfico, delito de policía).
	if collider.has_method("take_damage"):
		collider.take_damage(amount, impulse, from_player)
		handled = true

	return handled
