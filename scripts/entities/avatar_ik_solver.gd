class_name AvatarIKSolver
extends RefCounted
## Utilitário puro de cinemática inversa analítica (2 ossos) para pernas e braços do avatar.


static func solve_leg_ik(
	hip_pivot: Node3D,
	knee_pivot: Node3D,
	rel: Vector3,
	upper_len: float,
	lower_len: float
) -> void:
	var dist_yz: float = Vector2(rel.y, rel.z).length()
	var dist: float = clampf(dist_yz, 0.08, upper_len + lower_len - 0.006)
	var base_ang: float = atan2(-rel.z, -rel.y)
	var cos_alpha: float = clampf(
		(upper_len * upper_len + dist * dist - lower_len * lower_len) / (2.0 * upper_len * dist),
		-1.0,
		1.0
	)
	var alpha: float = acos(cos_alpha)
	var cos_knee: float = clampf(
		(upper_len * upper_len + lower_len * lower_len - dist * dist) / (2.0 * upper_len * lower_len),
		-1.0,
		1.0
	)
	var knee_bend: float = PI - acos(cos_knee)
	var hip_roll: float = clampf(atan2(rel.x, maxf(-rel.y, 0.15)), -0.35, 0.35)

	hip_pivot.rotation = Vector3(base_ang + alpha, 0.0, hip_roll)
	knee_pivot.rotation = Vector3(-knee_bend, 0.0, 0.0)


static func solve_arm_ik(
	shoulder_pivot: Node3D,
	elbow_pivot: Node3D,
	shoulder_pos: Vector3,
	target_pos: Vector3,
	pole_hint: Vector3,
	upper_len: float,
	lower_len: float
) -> void:
	blend_arm_ik(shoulder_pivot, elbow_pivot, shoulder_pos, target_pos, pole_hint, upper_len, lower_len, 1.0)


static func blend_arm_ik(
	shoulder_pivot: Node3D,
	elbow_pivot: Node3D,
	shoulder_pos: Vector3,
	target_pos: Vector3,
	pole_hint: Vector3,
	upper_len: float,
	lower_len: float,
	weight: float
) -> void:
	if weight <= 0.001:
		return
	var to_target: Vector3 = target_pos - shoulder_pos
	var raw_len: float = to_target.length()
	if raw_len < 0.001:
		return
	var dir: Vector3 = to_target / raw_len
	var dist: float = clampf(raw_len, 0.06, upper_len + lower_len - 0.005)
	var cos_alpha: float = clampf(
		(upper_len * upper_len + dist * dist - lower_len * lower_len) / (2.0 * upper_len * dist),
		-1.0,
		1.0
	)
	var alpha: float = acos(cos_alpha)

	var bend_vec: Vector3 = pole_hint - dir * pole_hint.dot(dir)
	if bend_vec.length_squared() < 0.0001:
		bend_vec = Vector3.DOWN - dir * Vector3.DOWN.dot(dir)
	var bend_dir: Vector3 = bend_vec.normalized()

	var upper_dir: Vector3 = (dir * cos(alpha) + bend_dir * sin(alpha)).normalized()
	var elbow_pos: Vector3 = shoulder_pos + upper_dir * upper_len
	var lower_dir: Vector3 = (target_pos - elbow_pos).normalized()

	var upper_basis: Basis = basis_from_down_dir(upper_dir, -bend_dir)
	var lower_world_basis: Basis = basis_from_down_dir(lower_dir, -bend_dir)
	var elbow_local: Basis = upper_basis.inverse() * lower_world_basis

	if weight >= 0.999:
		shoulder_pivot.basis = upper_basis
		elbow_pivot.basis = elbow_local
	else:
		shoulder_pivot.basis = shoulder_pivot.basis.slerp(upper_basis, weight)
		elbow_pivot.basis = elbow_pivot.basis.slerp(elbow_local, weight)


static func basis_from_down_dir(down_dir: Vector3, ref_forward: Vector3) -> Basis:
	var y_axis: Vector3 = -down_dir.normalized()
	var z_hint: Vector3 = -ref_forward
	if absf(y_axis.dot(z_hint.normalized())) > 0.96:
		z_hint = Vector3.RIGHT
	var x_axis: Vector3 = y_axis.cross(z_hint).normalized()
	var z_axis: Vector3 = x_axis.cross(y_axis).normalized()
	return Basis(x_axis, y_axis, z_axis)
