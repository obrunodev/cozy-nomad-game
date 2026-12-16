class_name AvatarBikePoseHelper
extends RefCounted
## Calcula e aplica a postura do ciclista na bicicleta: balanço sincronizado ao pedivela,
## inclinação em subidas/descidas, absorção no pouso e IK de mãos/pés nos apoios reais.


static func update_riding_pose(
	rig: PlayerAvatarRig,
	delta: float,
	bike_pivot_world: Transform3D,
	seat_world: Vector3,
	left_grip_world: Vector3,
	right_grip_world: Vector3,
	left_pedal_world: Vector3,
	right_pedal_world: Vector3,
	head_look_yaw: float,
	head_look_pitch: float,
	pedal_effort: float,
	crank_angle: float,
	bike_pitch: float,
	landing_squat: float
) -> void:
	rig.idle_fidget.reset()
	if rig.get_parent() as Node3D == null:
		return

	# Alinha o rig exatamente ao Transform3D do BikePivot (acompanha pitch, lean e compressão)
	rig.global_transform = bike_pivot_world

	var rig_inv: Transform3D = rig.global_transform.affine_inverse()
	var seat_local: Vector3 = rig_inv * seat_world
	var l_grip_local: Vector3 = rig_inv * left_grip_world
	var r_grip_local: Vector3 = rig_inv * right_grip_world
	var l_pedal_local: Vector3 = rig_inv * left_pedal_world
	var r_pedal_local: Vector3 = rig_inv * right_pedal_world

	var pitch_t: float = 1.0 - exp(-9.5 * delta)
	rig.smooth_bike_pitch = lerpf(rig.smooth_bike_pitch, bike_pitch, pitch_t)
	var eff: float = clampf(pedal_effort, 0.0, 1.0)
	var climb_t: float = clampf(rig.smooth_bike_pitch / deg_to_rad(22.0), 0.0, 1.0)
	var descend_t: float = clampf(-rig.smooth_bike_pitch / deg_to_rad(22.0), 0.0, 1.0)
	var squat_abs: float = clampf(landing_squat, 0.0, 0.13)

	# Balanço lateral e leve bombeamento vertical sincronizados com o ciclo real do pedivela
	var sway_z: float = -sin(crank_angle) * 0.040 * eff
	var pedal_bob_y: float = absf(sin(crank_angle)) * 0.012 * eff

	# Quadril adapta-se a subidas (avança e ergue leve ao pedalar), descidas (recua e agacha) e pouso
	var hip_offset := Vector3(
		0.0,
		0.028 * climb_t * eff - 0.055 * descend_t - squat_abs * 0.42 + pedal_bob_y,
		-0.042 * climb_t + 0.035 * descend_t + squat_abs * 0.22
	)
	rig.torso_pivot.position = seat_local + hip_offset

	var torso_pitch: float = (
		-0.49
		- 0.05 * eff
		- 0.14 * climb_t
		+ 0.04 * descend_t
		- squat_abs * 1.05
	)
	rig.torso_pivot.rotation = Vector3(torso_pitch, 0.0, sway_z)

	# Cabeça compensa o tronco e antecipa o horizonte em subidas/descidas mantendo olhar livre
	var clamped_yaw: float = clampf(head_look_yaw, deg_to_rad(-55.0), deg_to_rad(55.0))
	var clamped_pitch: float = clampf(head_look_pitch * 0.45, deg_to_rad(-22.0), deg_to_rad(25.0))
	var horizon_comp: float = -rig.smooth_bike_pitch * 0.28 + squat_abs * 0.65
	rig.head_pivot.rotation = Vector3(
		-torso_pitch * 0.88 + horizon_comp + clamped_pitch,
		clamped_yaw,
		-sway_z * 0.5
	)

	# Braços permanecem acoplados às manoplas via IK no espaço local do tronco
	rig.left_arm_pivot.position = PlayerAvatarRig.SHOULDER_LOCAL_L
	rig.right_arm_pivot.position = PlayerAvatarRig.SHOULDER_LOCAL_R
	var torso_inv: Transform3D = rig.torso_pivot.transform.affine_inverse()
	AvatarIKSolver.solve_arm_ik(
		rig.left_arm_pivot,
		rig.left_elbow_pivot,
		PlayerAvatarRig.SHOULDER_LOCAL_L,
		torso_inv * l_grip_local,
		Vector3(-0.38, -0.72, 0.58).normalized(),
		PlayerAvatarRig.ARM_UPPER_LEN,
		PlayerAvatarRig.ARM_LOWER_LEN
	)
	AvatarIKSolver.solve_arm_ik(
		rig.right_arm_pivot,
		rig.right_elbow_pivot,
		PlayerAvatarRig.SHOULDER_LOCAL_R,
		torso_inv * r_grip_local,
		Vector3(0.38, -0.72, 0.58).normalized(),
		PlayerAvatarRig.ARM_UPPER_LEN,
		PlayerAvatarRig.ARM_LOWER_LEN
	)

	# Quadril e joelhos seguem o deslocamento do selim e os pedais girando via IK analítico
	var leg_hip_base: Vector3 = seat_local + hip_offset * 0.65
	var l_hip_pos: Vector3 = leg_hip_base + Vector3(-0.12, 0.0, 0.0)
	var r_hip_pos: Vector3 = leg_hip_base + Vector3(0.12, 0.0, 0.0)
	rig.left_leg_pivot.position = l_hip_pos
	rig.right_leg_pivot.position = r_hip_pos
	AvatarIKSolver.solve_leg_ik(
		rig.left_leg_pivot, rig.left_knee_pivot, l_pedal_local - l_hip_pos,
		PlayerAvatarRig.LEG_UPPER_LEN, PlayerAvatarRig.LEG_LOWER_LEN
	)
	AvatarIKSolver.solve_leg_ik(
		rig.right_leg_pivot, rig.right_knee_pivot, r_pedal_local - r_hip_pos,
		PlayerAvatarRig.LEG_UPPER_LEN, PlayerAvatarRig.LEG_LOWER_LEN
	)

	rig.apply_backpack_lag(delta, pedal_bob_y - squat_abs * 0.60, eff * 0.4 + climb_t * 0.25, 0.0)
