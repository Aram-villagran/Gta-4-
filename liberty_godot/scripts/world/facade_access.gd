extends Node3D
## Punto de acceso funcional en una fachada del distrito. Lo colocan los
## builders en lotes elegidos por DistrictEconomySolver.has_access(): el
## jugador puede llamar al interfono de la vivienda o del local.
##
## Coste: O(1) por consulta y cero asignaciones por cuadro. get_prompt() solo
## compara una distancia al cuadrado y devuelve una constante, y el estado es un
## unico entero escalar. La malla se crea una vez al construir la fachada.

const RANGE := 2.8
const RANGE_SQ := RANGE * RANGE
const PROMPT_HOME := "E - Llamar al interfono"
const PROMPT_SHOP := "E - Tocar el timbre del local"
const REPLY_HOME := "Nadie responde. Dentro suena una television."
const REPLY_SHOP := "El local esta cerrado, pero el timbre enciende el neon."
const REPLY_AGAIN := "Ya has llamado. Mejor no insistir."

## 0 = vecinal, 1 = comercial. Se fija con setup() antes de entrar al arbol.
var _kind := 0
var _used := 0


## Coloca el marcador, lo une al grupo de interactuables y construye su puerta.
## Las manzanas de streaming ya dibujan el portal en su lote: van sin puerta.
func setup(kind: int, facing := 0.0, with_door := true) -> void:
	_kind = kind if kind == 1 else 0
	rotation.y = facing
	add_to_group(&"interactables")
	if with_door:
		_build_door()


## Texto del HUD: vacio si el jugador esta lejos o no es valido.
func get_prompt(player) -> String:
	if player == null or not is_instance_valid(player):
		return ""
	if player.global_position.distance_squared_to(global_position) > RANGE_SQ:
		return ""
	return PROMPT_SHOP if _kind == 1 else PROMPT_HOME


## Interaccion: una linea de ambiente, sin efectos secundarios ni allocs.
func interact(player) -> String:
	if player == null or not is_instance_valid(player):
		return ""
	if player.global_position.distance_squared_to(global_position) > RANGE_SQ:
		return ""
	_used += 1
	if _used > 1:
		return REPLY_AGAIN
	return REPLY_SHOP if _kind == 1 else REPLY_HOME


## Puerta empotrada de una sola malla, sin sombra (no cuesta un pase extra).
## El marcador ya está a media altura de la hoja (1,05 m sobre la acera).
func _build_door() -> void:
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.9, 2.1, 0.1)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.12, 0.13, 0.15)
	material.roughness = 0.55 if _kind == 0 else 0.35
	material.metallic = 0.0 if _kind == 0 else 0.4
	mesh.material = material
	var door := MeshInstance3D.new()
	door.name = "AccessDoor"
	door.mesh = mesh
	door.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(door)
