extends RefCounted
## Atropello de un peatón cinemático: busca el vehículo que lo golpeó en las
## colisiones de move_and_slide y calcula el vector de lanzamiento físico de
## ragdoll_impulse.gd (restitución frontal, deslizamiento por el capó y subida
## según la altura del paragolpes). Sin asignaciones: solo escalares y nodos.

const RagdollImpulse := preload("res://scripts/physics/ragdoll_impulse.gd")
## Por debajo de esto el coche solo empuja: no hay atropello.
const MIN_SPEED := 3.0
## Altura del paragolpes por defecto y con meta "bumper_height" por modelo.
const BUMPER_META := "bumper_height"


## Primer vehículo rápido entre las colisiones del último move_and_slide.
static func find_hit(body: CharacterBody3D) -> RigidBody3D:
	for i in body.get_slide_collision_count():
		var collider := body.get_slide_collision(i).get_collider()
		# El tipo primero: descarta el suelo sin buscar grupos.
		if not collider is RigidBody3D or not (collider as Node).is_in_group("vehicles"):
			continue
		var car := collider as RigidBody3D
		if car.linear_velocity.length_squared() > MIN_SPEED * MIN_SPEED:
			return car
	return null


## Velocidad de salida del peatón: contacto coche -> peatón en el plano.
static func launch(car: RigidBody3D, ped: Node3D) -> Vector3:
	var normal := ped.global_position - car.global_position
	var bumper := float(car.get_meta(BUMPER_META, RagdollImpulse.DEFAULT_BUMPER))
	var v := RagdollImpulse.vehicle_launch(car.linear_velocity, normal, bumper)
	# Golpe de refilón (contacto casi lateral): empuje a lo largo del coche.
	return v if v != Vector3.ZERO else RagdollImpulse.vehicle_launch(car.linear_velocity)
