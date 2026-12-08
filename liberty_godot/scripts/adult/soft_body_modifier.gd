class_name SoftBodyModifier
extends SkeletonModifier3D
# Resorte critico-amortiguado por hueso blando. 2 ejes sobre el eje del hueso.
# La pose de reposo se captura antes de simular: escribir sin capturar acumula.

@export var frequency := 1.6
@export var damping := 0.42
@export var max_deg := 10.0
@export var gravity_scale := 1.0
@export var substeps := 2

var _skel: Skeleton3D
var _body: CharacterBody3D
var _bones: Array[int] = []
var _rest: Array[Quaternion] = []
var _off: Array[Vector2] = []
var _vel: Array[Vector2] = []
var _cadence := 0.0

func configure(skel: Skeleton3D, bones: Array[int]) -> void:
	_skel = skel
	_bones = bones
	_rest.resize(bones.size())
	_off.resize(bones.size())
	_vel.resize(bones.size())
	_off.fill(Vector2.ZERO)
	_vel.fill(Vector2.ZERO)
	var p := skel.get_parent()
	while p != null and _body == null:
		if p is CharacterBody3D:
			_body = p
		p = p.get_parent()

func pulse(amount: float) -> void:
	_cadence += amount

func _process_modification() -> void:
	if _skel == null or _bones.is_empty():
		return
	var n := _bones.size()
	for i in n:
		_rest[i] = _skel.get_bone_pose_rotation(_bones[i])
	
	var g := _skel.global_transform.basis.inverse() * Vector3.DOWN * gravity_scale
	var base := Vector2(g.z, g.y)
	if _body != null:
		var v := _body.global_transform.basis.inverse() * _body.velocity
		base += Vector2(v.z, v.y) * 0.8
	base.y += _cadence
	_cadence = 0.0
	
	var dt := get_process_delta_time() / float(maxi(substeps, 1))
	var k := pow(TAU * frequency, 2.0)
	var c := 2.0 * damping * TAU * frequency
	var max_rad := deg_to_rad(max_deg)
	
	for _s in substeps:
		for i in n:
			_vel[i] += (base - _off[i] * k - _vel[i] * c) * dt
			_off[i] += _vel[i] * dt
			if _off[i].length() > max_rad:
				_off[i] = _off[i].normalized() * max_rad
				_vel[i] *= 0.4
	
	for i in n:
		var q := Quaternion(Vector3.RIGHT, _off[i].x) * Quaternion(Vector3.UP, _off[i].y)
		_skel.set_bone_pose_rotation(_bones[i], _rest[i] * q)
