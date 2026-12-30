extends RefCounted
## Repintado de vehículos por instancia. El chasis comparte material con las
## demás copias de la escena, así que se aplica un override propio al nodo.

const AutomotiveShader := preload("res://scripts/vehicle/automotive_shader.gd")
const BezierCarBody := preload("res://scripts/vehicles/visual/bezier_car_body.gd")

const PALETTE: Array[Color] = [
	Color(0.72, 0.10, 0.10),  # rojo
	Color(0.10, 0.28, 0.62),  # azul
	Color(0.10, 0.45, 0.22),  # verde
	Color(0.78, 0.66, 0.12),  # amarillo
	Color(0.85, 0.85, 0.88),  # blanco perla
	Color(0.12, 0.12, 0.14),  # negro
	Color(0.55, 0.16, 0.55),  # morado
]


## Aplica un color de carrocería nuevo sin afectar a los demás vehículos.
static func repaint(vehicle: Node3D, color: Color) -> void:
	var chassis := vehicle.get_node_or_null("Chassis") as MeshInstance3D
	if chassis == null:
		return
	var profile := {"color": color, "finish": 1.0}
	var material := AutomotiveShader.paint(profile, str(vehicle.get("vehicle_class")))
	BezierCarBody.tint(vehicle, material)
	# Firma estable para que la policía distinga este repintado sin acoplarse.
	vehicle.set_meta("paint_id", color.to_html(false))


## Color aleatorio distinto al actual, para que el cambio se note.
static func random_color() -> Color:
	return PALETTE[randi() % PALETTE.size()]
