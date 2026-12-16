class_name PlayerAvatarRig
extends Node3D
## Rig articulado modular do avatar com animações procedurais a pé (idle, caminhada, corrida, pulo/pouso)
## e acoplamento completo na bicicleta (selim, mãos nas manoplas e IK analítico 2-ossos nos pedais).

signal footstep_triggered(is_left: bool, speed_ratio: float)

const HIP_Y: float = 0.80
const LEG_UPPER_LEN: float = 0.40
const LEG_LOWER_LEN: float = 0.40
const ARM_UPPER_LEN: float = 0.27
const ARM_LOWER_LEN: float = 0.27
const SHOULDER_LOCAL_L: Vector3 = Vector3(-0.30, 0.52, 0.0)
const SHOULDER_LOCAL_R: Vector3 = Vector3(0.30, 0.52, 0.0)
const BACKPACK_BASE_LOCAL: Vector3 = Vector3(0.0, 0.32, 0.21)

var appearance: AvatarAppearanceData = AvatarAppearanceData.create_default()
var idle_fidget: AvatarIdleFidget = AvatarIdleFidget.new()

var torso_pivot: Node3D = null
var head_pivot: Node3D = null
var hair_hat_slot: Node3D = null
var left_arm_pivot: Node3D = null
var left_elbow_pivot: Node3D = null
var right_arm_pivot: Node3D = null
var right_elbow_pivot: Node3D = null
var left_leg_pivot: Node3D = null
var left_knee_pivot: Node3D = null
var right_leg_pivot: Node3D = null
var right_knee_pivot: Node3D = null
var backpack_slot: Node3D = null

var _torso_mi: MeshInstance3D = null
var _head_mi: MeshInstance3D = null
var _hair_mi: MeshInstance3D = null
var _left_uarm_mi: MeshInstance3D = null
var _left_farm_mi: MeshInstance3D = null
var _right_uarm_mi: MeshInstance3D = null
var _right_farm_mi: MeshInstance3D = null
var _left_thigh_mi: MeshInstance3D = null
var _left_shin_mi: MeshInstance3D = null
var _right_thigh_mi: MeshInstance3D = null
var _right_shin_mi: MeshInstance3D = null

var gait_phase: float = 0.0
var _idle_time: float = 0.0
var _smooth_move_blend: float = 0.0
var _smooth_sprint_blend: float = 0.0
var _land_dip: float = 0.0
var _land_dip_vel: float = 0.0
var _backpack_lag_y: float = 0.0
var _backpack_lag_pitch: float = 0.0
var _was_on_floor: bool = true
var _prev_vy: float = 0.0
var _last_step_half: int = 0
var _built: bool = false


func setup(p_backpack_slot: Node3D, p_appearance: AvatarAppearanceData = null) -> void:
	if p_appearance != null:
		appearance = p_appearance
	if not _built:
		_build_hierarchy(p_backpack_slot)
	apply_appearance(appearance)
	reset_neutral_pose()


func apply_appearance(p_appearance: AvatarAppearanceData) -> void:
	if p_appearance == null:
		return
	appearance = p_appearance
	if not _built:
		return
	_torso_mi.mesh = EntityMeshes.get_player_torso_mesh(appearance)
	_head_mi.mesh = EntityMeshes.get_player_head_mesh(appearance)
	_hair_mi.mesh = EntityMeshes.get_player_hair_mesh(appearance)
	var uarm: ArrayMesh = EntityMeshes.get_player_upper_arm_mesh(appearance)
	var farm: ArrayMesh = EntityMeshes.get_player_forearm_mesh(appearance)
	var thigh: ArrayMesh = EntityMeshes.get_player_thigh_mesh(appearance)
	var shin: ArrayMesh = EntityMeshes.get_player_shin_boot_mesh(appearance)
	_left_uarm_mi.mesh = uarm
	_right_uarm_mi.mesh = uarm
	_left_farm_mi.mesh = farm
	_right_farm_mi.mesh = farm
	_left_thigh_mi.mesh = thigh
	_right_thigh_mi.mesh = thigh
	_left_shin_mi.mesh = shin
	_right_shin_mi.mesh = shin
	AvatarCosmeticsHelper.apply_cosmetics(self, appearance)


func reset_neutral_pose() -> void:
	if not _built:
		return
	transform = Transform3D.IDENTITY
	torso_pivot.position = Vector3(0.0, HIP_Y, 0.0)
	torso_pivot.rotation = Vector3.ZERO
	head_pivot.rotation = Vector3.ZERO
	left_arm_pivot.position = SHOULDER_LOCAL_L
	right_arm_pivot.position = SHOULDER_LOCAL_R
	left_arm_pivot.basis = Basis.IDENTITY
	right_arm_pivot.basis = Basis.IDENTITY
	left_elbow_pivot.basis = Basis.IDENTITY
	right_elbow_pivot.basis = Basis.IDENTITY
	left_leg_pivot.position = Vector3(-0.12, HIP_Y, 0.0)
	right_leg_pivot.position = Vector3(0.12, HIP_Y, 0.0)
	left_leg_pivot.rotation = Vector3.ZERO
	right_leg_pivot.rotation = Vector3.ZERO
	left_knee_pivot.rotation = Vector3.ZERO
	right_knee_pivot.rotation = Vector3.ZERO
	if backpack_slot != null:
		backpack_slot.visible = true
		backpack_slot.position = BACKPACK_BASE_LOCAL
		backpack_slot.rotation = Vector3.ZERO
	_land_dip = 0.0
	_land_dip_vel = 0.0
	_smooth_move_blend = 0.0
	_smooth_sprint_blend = 0.0
	idle_fidget.reset()


## Atualiza animação procedural a pé (idle vivo + fidgets aleatórios, caminhada/corrida e pulo/pouso).
func update_on_foot(
	delta: float,
	horiz_speed: float,
	vertical_vel: float,
	on_floor: bool,
	is_sprinting: bool,
	look_pitch_rad: float,
	turn_rate_rad: float = 0.0,
	is_third_person: bool = false
) -> void:
	if not _built:
		return

	# Garante alinhamento neutro do rig raiz ao voltar da bicicleta
	transform = Transform3D.IDENTITY

	# Detecta aterrissagem para pulso de compressão elástico
	if on_floor and not _was_on_floor and _prev_vy < -1.8:
		var impact: float = clampf(-_prev_vy / 11.0, 0.12, 0.95)
		_land_dip = maxf(_land_dip, impact * 0.11)
		_land_dip_vel = 0.0
	_was_on_floor = on_floor
	_prev_vy = vertical_vel

	# Mola amortecida para compressão de aterrissagem
	_land_dip_vel += (-_land_dip * 110.0 - _land_dip_vel * 16.0) * delta
	_land_dip = clampf(_land_dip + _land_dip_vel * delta, -0.02, 0.14)

	_idle_time += delta
	var target_move: float = clampf(horiz_speed / 3.8, 0.0, 1.0)
	var target_sprint: float = clampf((horiz_speed - 4.4) / 2.6, 0.0, 1.0) if is_sprinting else 0.0
	var blend_t: float = 1.0 - exp(-12.0 * delta)
	_smooth_move_blend = lerpf(_smooth_move_blend, target_move, blend_t)
	_smooth_sprint_blend = lerpf(_smooth_sprint_blend, target_sprint, blend_t)
	var move_blend: float = _smooth_move_blend
	var sprint_blend: float = _smooth_sprint_blend

	if on_floor and horiz_speed > 0.22:
		var stride_freq: float = lerpf(5.6, 9.6, clampf(horiz_speed / 7.0, 0.0, 1.0))
		gait_phase += delta * stride_freq
		# Dispara passo no contato do calcanhar (picos de sin em PI/2 + k*PI)
		var cur_half: int = int(floorf((gait_phase - PI * 0.5) / PI))
		if cur_half != _last_step_half:
			_last_step_half = cur_half
			footstep_triggered.emit((cur_half % 2) == 0, clampf(horiz_speed / 7.0, 0.25, 1.0))
	else:
		# Retorna suavemente a fase para repouso quando parado
		var nearest_pi: float = roundf(gait_phase / PI) * PI
		gait_phase = lerpf(gait_phase, nearest_pi, clampf(delta * 9.0, 0.0, 1.0))
		_last_step_half = int(floorf((gait_phase - PI * 0.5) / PI))

	var fidget: AvatarIdleFidget.FidgetPose = idle_fidget.step(delta, on_floor and horiz_speed < 0.18)

	var s: float = sin(gait_phase)
	var c: float = cos(gait_phase)
	var breathe: float = sin(_idle_time * 2.2)

	var leg_amp: float = lerpf(0.54, 0.88, sprint_blend) * move_blend
	var arm_amp: float = lerpf(0.46, 0.86, sprint_blend) * move_blend
	var bob_amp: float = lerpf(0.024, 0.050, sprint_blend) * move_blend

	# Quadril sobe no apoio médio (s = 0) e desce suavemente no impacto do passo (|s| = 1)
	var walk_bob: float = (0.55 - absf(s)) * bob_amp
	var torso_bob: float = walk_bob + breathe * 0.008 * (1.0 - move_blend * 0.7) - _land_dip
	var hip_sway_x: float = -c * 0.015 * move_blend if on_floor else 0.0
	var air_tuck: float = 0.0 if on_floor else clampf(0.35 + vertical_vel * 0.04, 0.10, 0.65)
	var turn_bank: float = clampf(turn_rate_rad * 0.032, -0.11, 0.11) * move_blend

	# Tronco e quadril
	torso_pivot.position = Vector3(hip_sway_x, HIP_Y + torso_bob, 0.0) + fidget.torso_pos_offset
	var lean_fwd: float = (-0.05 * move_blend - 0.12 * sprint_blend) if on_floor else -0.08
	var torso_yaw: float = -s * 0.085 * move_blend if on_floor else 0.0
	var torso_roll: float = (c * 0.028 * move_blend + turn_bank) if on_floor else 0.0
	torso_pivot.rotation = Vector3(lean_fwd - _land_dip * 0.7, torso_yaw, torso_roll) + fidget.torso_rot_offset

	# Cabeça: em 1ª pessoa segue o pitch do olhar; em 3ª pessoa mantém horizonte natural e olha na curva
	var head_p: float = 0.0 if is_third_person else clampf(look_pitch_rad * 0.45, deg_to_rad(-28.0), deg_to_rad(28.0))
	var turn_glance: float = clampf(turn_rate_rad * 0.075, -0.32, 0.32) * move_blend
	head_pivot.rotation = Vector3(
		head_p - torso_pivot.rotation.x * 0.45,
		-torso_yaw * 0.65 + turn_glance,
		breathe * 0.014 - turn_bank * 0.4
	) + fidget.head_rot_offset

	# Pernas e joelhos (joelho dobra durante o avanço/balanço da perna: cos(phase - 0.25) > 0)
	left_leg_pivot.position = Vector3(-0.12 + hip_sway_x * 0.5, HIP_Y - _land_dip * 0.85, 0.0)
	right_leg_pivot.position = Vector3(0.12 + hip_sway_x * 0.5, HIP_Y - _land_dip * 0.85, 0.0)

	if on_floor:
		var swing_c: float = cos(gait_phase - 0.25)
		var l_hip: float = s * leg_amp + _land_dip * 2.4
		var r_hip: float = -s * leg_amp + _land_dip * 2.4
		var knee_gain: float = (0.68 + 0.42 * sprint_blend) * move_blend
		var stance_ease: float = 0.07 * move_blend
		var l_knee: float = -maxf(0.0, swing_c) * knee_gain - stance_ease - _land_dip * 4.5
		var r_knee: float = -maxf(0.0, -swing_c) * knee_gain - stance_ease - _land_dip * 4.5
		left_leg_pivot.rotation = Vector3(l_hip, 0.0, 0.0)
		right_leg_pivot.rotation = Vector3(r_hip, 0.0, 0.0)
		left_knee_pivot.rotation = Vector3(clampf(l_knee, -1.40, 0.0), 0.0, 0.0)
		right_knee_pivot.rotation = Vector3(clampf(r_knee, -1.40, 0.0), 0.0, 0.0)
	else:
		left_leg_pivot.rotation = Vector3(0.45 * air_tuck, 0.0, 0.0)
		right_leg_pivot.rotation = Vector3(-0.18 * air_tuck, 0.0, 0.0)
		left_knee_pivot.rotation = Vector3(-0.82 * air_tuck, 0.0, 0.0)
		right_knee_pivot.rotation = Vector3(-0.48 * air_tuck, 0.0, 0.0)

	# Braços em oposição às pernas + dobra natural nos cotovelos + animações aleatórias ociosas
	left_arm_pivot.position = SHOULDER_LOCAL_L
	right_arm_pivot.position = SHOULDER_LOCAL_R
	if on_floor:
		var idle_sway: float = breathe * 0.032
		var l_arm_x: float = -s * arm_amp
		var r_arm_x: float = s * arm_amp
		var l_elbow_x: float = lerpf(0.16, 0.72, sprint_blend) * move_blend + maxf(0.0, l_arm_x) * 0.42 + 0.08 * (1.0 - move_blend)
		var r_elbow_x: float = lerpf(0.16, 0.72, sprint_blend) * move_blend + maxf(0.0, r_arm_x) * 0.42 + 0.08 * (1.0 - move_blend)
		var l_arm_euler := Vector3(l_arm_x, 0.0, -0.06 - idle_sway)
		var r_arm_euler := Vector3(r_arm_x, 0.0, 0.06 + idle_sway)
		var l_elb_euler := Vector3(l_elbow_x, 0.0, 0.0)
		var r_elb_euler := Vector3(r_elbow_x, 0.0, 0.0)

		if fidget.use_left_arm_euler:
			var keep_l: float = 1.0 - clampf(fidget.weight, 0.0, 1.0)
			l_arm_euler = l_arm_euler * keep_l + fidget.left_arm_euler
			l_elb_euler = l_elb_euler * keep_l + fidget.left_elbow_euler
		if fidget.use_right_arm_euler:
			var keep_r: float = 1.0 - clampf(fidget.weight, 0.0, 1.0)
			r_arm_euler = r_arm_euler * keep_r + fidget.right_arm_euler
			r_elb_euler = r_elb_euler * keep_r + fidget.right_elbow_euler

		left_arm_pivot.basis = Basis.from_euler(l_arm_euler)
		right_arm_pivot.basis = Basis.from_euler(r_arm_euler)
		left_elbow_pivot.basis = Basis.from_euler(l_elb_euler)
		right_elbow_pivot.basis = Basis.from_euler(r_elb_euler)

		if fidget.use_left_arm_ik:
			AvatarIKSolver.blend_arm_ik(
				left_arm_pivot, left_elbow_pivot, SHOULDER_LOCAL_L,
				fidget.left_hand_target, fidget.left_arm_pole,
				ARM_UPPER_LEN, ARM_LOWER_LEN, clampf(fidget.weight * 3.0, 0.0, 1.0)
			)
		if fidget.use_right_arm_ik:
			AvatarIKSolver.blend_arm_ik(
				right_arm_pivot, right_elbow_pivot, SHOULDER_LOCAL_R,
				fidget.right_hand_target, fidget.right_arm_pole,
				ARM_UPPER_LEN, ARM_LOWER_LEN, clampf(fidget.weight * 3.0, 0.0, 1.0)
			)
	else:
		left_arm_pivot.basis = Basis.from_euler(Vector3(0.32, 0.0, -0.42))
		right_arm_pivot.basis = Basis.from_euler(Vector3(0.28, 0.0, 0.42))
		left_elbow_pivot.basis = Basis.from_euler(Vector3(0.45, 0.0, 0.0))
		right_elbow_pivot.basis = Basis.from_euler(Vector3(0.45, 0.0, 0.0))

	# Balanço secundário suave na mochila (+ puxão ao ajeitar alças)
	_update_backpack_lag(delta, torso_bob, move_blend, sprint_blend, fidget.backpack_y_offset)


## Acopla o avatar completamente à bicicleta (selim, guidão virando e pedais girando via IK analítico).
func update_riding_bike(
	delta: float,
	bike_pivot_world: Transform3D,
	seat_world: Vector3,
	left_grip_world: Vector3,
	right_grip_world: Vector3,
	left_pedal_world: Vector3,
	right_pedal_world: Vector3,
	head_look_yaw: float,
	head_look_pitch: float,
	pedal_effort: float
) -> void:
	if not _built:
		return
	idle_fidget.reset()
	var parent_node: Node3D = get_parent() as Node3D
	if parent_node == null:
		return

	# Alinha o rig exatamente ao Transform3D do BikePivot (acompanha pitch, roll/lean e compressão!)
	global_transform = bike_pivot_world

	var rig_inv: Transform3D = global_transform.affine_inverse()
	var seat_local: Vector3 = rig_inv * seat_world
	var l_grip_local: Vector3 = rig_inv * left_grip_world
	var r_grip_local: Vector3 = rig_inv * right_grip_world
	var l_pedal_local: Vector3 = rig_inv * left_pedal_world
	var r_pedal_local: Vector3 = rig_inv * right_pedal_world

	_idle_time += delta
	var sway_z: float = sin(_idle_time * 5.0) * 0.025 * pedal_effort

	# Quadril assentado no selim + tronco inclinado para frente em postura de ciclista
	torso_pivot.position = seat_local + Vector3(0.0, 0.0, 0.0)
	var torso_pitch: float = -0.49 - 0.04 * pedal_effort
	torso_pivot.rotation = Vector3(torso_pitch, 0.0, sway_z)

	# Cabeça compensa a inclinação do tronco e acompanha o olhar livre da câmera
	var clamped_yaw: float = clampf(head_look_yaw, deg_to_rad(-55.0), deg_to_rad(55.0))
	var clamped_pitch: float = clampf(head_look_pitch * 0.45, deg_to_rad(-22.0), deg_to_rad(25.0))
	head_pivot.rotation = Vector3(-torso_pitch * 0.88 + clamped_pitch, clamped_yaw, -sway_z * 0.5)

	# Braços seguem exatamente as manoplas do guidão (IK 2-ossos no espaço do TorsoPivot)
	left_arm_pivot.position = SHOULDER_LOCAL_L
	right_arm_pivot.position = SHOULDER_LOCAL_R
	var torso_inv: Transform3D = torso_pivot.transform.affine_inverse()
	AvatarIKSolver.solve_arm_ik(
		left_arm_pivot,
		left_elbow_pivot,
		SHOULDER_LOCAL_L,
		torso_inv * l_grip_local,
		Vector3(-0.38, -0.72, 0.58).normalized(),
		ARM_UPPER_LEN,
		ARM_LOWER_LEN
	)
	AvatarIKSolver.solve_arm_ik(
		right_arm_pivot,
		right_elbow_pivot,
		SHOULDER_LOCAL_R,
		torso_inv * r_grip_local,
		Vector3(0.38, -0.72, 0.58).normalized(),
		ARM_UPPER_LEN,
		ARM_LOWER_LEN
	)

	# Pernas e joelhos seguem os pedais com IK 2-ossos no plano sagital
	var l_hip_pos: Vector3 = seat_local + Vector3(-0.12, 0.0, 0.0)
	var r_hip_pos: Vector3 = seat_local + Vector3(0.12, 0.0, 0.0)
	left_leg_pivot.position = l_hip_pos
	right_leg_pivot.position = r_hip_pos
	AvatarIKSolver.solve_leg_ik(left_leg_pivot, left_knee_pivot, l_pedal_local - l_hip_pos, LEG_UPPER_LEN, LEG_LOWER_LEN)
	AvatarIKSolver.solve_leg_ik(right_leg_pivot, right_knee_pivot, r_pedal_local - r_hip_pos, LEG_UPPER_LEN, LEG_LOWER_LEN)

	_update_backpack_lag(delta, sway_z * 0.2, pedal_effort * 0.4, 0.0)


## Pose relaxada sentada em banco ou deitada na rede (com balanço suave sincronizado).
func update_sitting_relax(
	delta: float,
	spot_kind: StringName,
	sway_angle: float,
	look_pitch_rad: float,
	look_yaw_rad: float,
	is_third_person: bool
) -> void:
	if not _built:
		return
	idle_fidget.reset()
	_idle_time += delta
	var breathe: float = sin(_idle_time * 1.9)
	var clamped_yaw: float = clampf(look_yaw_rad, deg_to_rad(-48.0), deg_to_rad(48.0))
	var clamped_pitch: float = clampf(look_pitch_rad * 0.35, deg_to_rad(-20.0), deg_to_rad(20.0))

	if spot_kind == &"hammock":
		transform = Transform3D(Basis(Vector3.FORWARD, sway_angle), Vector3.ZERO)
		torso_pivot.position = Vector3(0.0, 0.20 + breathe * 0.006, 0.06)
		torso_pivot.rotation = Vector3(0.84, 0.0, 0.0)
		head_pivot.rotation = Vector3(-0.46 + clamped_pitch, clamped_yaw, 0.0)
		left_leg_pivot.position = Vector3(-0.12, 0.16, 0.02)
		right_leg_pivot.position = Vector3(0.12, 0.16, 0.02)
		left_leg_pivot.rotation = Vector3(1.26, 0.0, 0.04)
		right_leg_pivot.rotation = Vector3(1.22, 0.0, -0.04)
		left_knee_pivot.rotation = Vector3(-0.22, 0.0, 0.0)
		right_knee_pivot.rotation = Vector3(-0.26, 0.0, 0.0)
		left_arm_pivot.position = SHOULDER_LOCAL_L
		right_arm_pivot.position = SHOULDER_LOCAL_R
		left_arm_pivot.basis = Basis.from_euler(Vector3(0.28, 0.0, -0.18))
		right_arm_pivot.basis = Basis.from_euler(Vector3(0.28, 0.0, 0.18))
		left_elbow_pivot.basis = Basis.from_euler(Vector3(0.75, 0.0, 0.0))
		right_elbow_pivot.basis = Basis.from_euler(Vector3(0.75, 0.0, 0.0))
		if backpack_slot != null:
			backpack_slot.visible = false
	else:
		transform = Transform3D.IDENTITY
		var torso_lean: float = -0.06 if spot_kind == &"fire_bench" else 0.05
		torso_pivot.position = Vector3(0.0, 0.07 + breathe * 0.005, 0.0)
		torso_pivot.rotation = Vector3(torso_lean, 0.0, 0.0)
		head_pivot.rotation = Vector3(
			(0.0 if is_third_person else clamped_pitch) - torso_lean * 0.5,
			clamped_yaw,
			breathe * 0.012
		)
		left_leg_pivot.position = Vector3(-0.12, 0.07, -0.02)
		right_leg_pivot.position = Vector3(0.12, 0.07, -0.02)
		left_leg_pivot.rotation = Vector3(1.36, 0.0, -0.03)
		right_leg_pivot.rotation = Vector3(1.36, 0.0, 0.03)
		left_knee_pivot.rotation = Vector3(-1.32, 0.0, 0.0)
		right_knee_pivot.rotation = Vector3(-1.32, 0.0, 0.0)
		left_arm_pivot.position = SHOULDER_LOCAL_L
		right_arm_pivot.position = SHOULDER_LOCAL_R
		var arm_fwd: float = 0.42 if spot_kind == &"fire_bench" else 0.24
		left_arm_pivot.basis = Basis.from_euler(Vector3(arm_fwd, 0.0, -0.08))
		right_arm_pivot.basis = Basis.from_euler(Vector3(arm_fwd, 0.0, 0.08))
		left_elbow_pivot.basis = Basis.from_euler(Vector3(0.88 if spot_kind == &"fire_bench" else 0.68, 0.14, 0.0))
		right_elbow_pivot.basis = Basis.from_euler(Vector3(0.88 if spot_kind == &"fire_bench" else 0.68, -0.14, 0.0))
		if backpack_slot != null:
			backpack_slot.visible = true
			_update_backpack_lag(delta, breathe * 0.005, 0.0, 0.0)


## Pose firme e relaxada de pesca na margem segurando a vara com as duas mãos.
func update_fishing(
	delta: float, rod_lift: float, look_pitch_rad: float, look_yaw_rad: float, is_third_person: bool
) -> void:
	if not _built:
		return
	idle_fidget.reset()
	transform = Transform3D.IDENTITY
	_idle_time += delta
	var breathe: float = sin(_idle_time * 1.8)
	var lift: float = clampf(rod_lift, -0.45, 1.0)
	var torso_pitch: float = -0.06 + lift * 0.10
	torso_pivot.position = Vector3(0.0, HIP_Y - 0.02 + breathe * 0.006, 0.0)
	torso_pivot.rotation = Vector3(torso_pitch, -0.08, 0.0)
	head_pivot.rotation = Vector3(
		(0.0 if is_third_person else clampf(look_pitch_rad * 0.35, -0.38, 0.38)) - torso_pitch * 0.5,
		clampf(look_yaw_rad, -0.96, 0.96) + 0.06,
		breathe * 0.012
	)
	left_leg_pivot.position = Vector3(-0.13, HIP_Y - 0.02, 0.03)
	right_leg_pivot.position = Vector3(0.13, HIP_Y - 0.02, -0.04)
	left_leg_pivot.rotation = Vector3(0.14, 0.06, -0.04)
	right_leg_pivot.rotation = Vector3(-0.08, -0.06, 0.04)
	left_knee_pivot.rotation = Vector3(-0.20, 0.0, 0.0)
	right_knee_pivot.rotation = Vector3(-0.14, 0.0, 0.0)
	left_arm_pivot.position = SHOULDER_LOCAL_L
	right_arm_pivot.position = SHOULDER_LOCAL_R
	AvatarIKSolver.solve_arm_ik(
		right_arm_pivot, right_elbow_pivot, SHOULDER_LOCAL_R,
		Vector3(0.24, 0.36 + lift * 0.22, -0.42 + lift * 0.12),
		Vector3(0.36, -0.75, 0.55).normalized(), ARM_UPPER_LEN, ARM_LOWER_LEN
	)
	AvatarIKSolver.solve_arm_ik(
		left_arm_pivot, left_elbow_pivot, SHOULDER_LOCAL_L,
		Vector3(0.09, 0.33 + lift * 0.17, -0.33 + lift * 0.06),
		Vector3(-0.36, -0.75, 0.55).normalized(), ARM_UPPER_LEN, ARM_LOWER_LEN
	)
	if backpack_slot != null:
		backpack_slot.visible = true
		_update_backpack_lag(delta, breathe * 0.005, 0.0, 0.0)


func get_right_hand_world_transform() -> Transform3D:
	if not _built or right_elbow_pivot == null:
		return global_transform
	return right_elbow_pivot.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.23, -0.03))


func _update_backpack_lag(
	delta: float, torso_bob: float, move_blend: float, sprint_blend: float, extra_y: float = 0.0
) -> void:
	if backpack_slot == null:
		return
	var target_y: float = -torso_bob * 0.35 + extra_y
	var target_pitch: float = -0.05 * move_blend - 0.06 * sprint_blend + absf(sin(gait_phase)) * 0.04 * move_blend
	var rate: float = clampf(delta * 10.0, 0.0, 1.0)
	_backpack_lag_y = lerpf(_backpack_lag_y, target_y, rate)
	_backpack_lag_pitch = lerpf(_backpack_lag_pitch, target_pitch, rate)
	backpack_slot.position = BACKPACK_BASE_LOCAL + Vector3(0.0, clampf(_backpack_lag_y, -0.05, 0.07), 0.0)
	backpack_slot.rotation = Vector3(_backpack_lag_pitch, 0.0, 0.0)


func _build_hierarchy(p_backpack_slot: Node3D) -> void:
	_built = true

	torso_pivot = Node3D.new()
	torso_pivot.name = "TorsoPivot"
	torso_pivot.position = Vector3(0.0, HIP_Y, 0.0)
	add_child(torso_pivot)

	_torso_mi = _make_avatar_mesh_node("TorsoMesh")
	torso_pivot.add_child(_torso_mi)

	# Adota o %BackpackSlot existente para acompanhar bob, respiração e inclinação do tronco
	backpack_slot = p_backpack_slot
	if backpack_slot != null:
		var slot_owner: Node = backpack_slot.owner
		if backpack_slot.get_parent() != null:
			backpack_slot.get_parent().remove_child(backpack_slot)
		torso_pivot.add_child(backpack_slot)
		if slot_owner != null:
			backpack_slot.owner = slot_owner
		backpack_slot.position = BACKPACK_BASE_LOCAL
		backpack_slot.rotation = Vector3.ZERO
		if backpack_slot.get_child_count() == 0:
			var pack_mi: MeshInstance3D = _make_avatar_mesh_node("StarterBackpack")
			pack_mi.mesh = EntityMeshes.get_backpack_mesh()
			backpack_slot.add_child(pack_mi)

	head_pivot = Node3D.new()
	head_pivot.name = "HeadPivot"
	head_pivot.position = Vector3(0.0, 0.58, 0.0)
	torso_pivot.add_child(head_pivot)

	_head_mi = _make_avatar_mesh_node("HeadMesh")
	head_pivot.add_child(_head_mi)

	hair_hat_slot = Node3D.new()
	hair_hat_slot.name = "HairHatSlot"
	head_pivot.add_child(hair_hat_slot)
	_hair_mi = _make_avatar_mesh_node("HairMesh")
	hair_hat_slot.add_child(_hair_mi)

	# Braço esquerdo
	left_arm_pivot = Node3D.new()
	left_arm_pivot.name = "LeftArmPivot"
	left_arm_pivot.position = SHOULDER_LOCAL_L
	torso_pivot.add_child(left_arm_pivot)
	_left_uarm_mi = _make_avatar_mesh_node("LeftUpperArmMesh")
	left_arm_pivot.add_child(_left_uarm_mi)

	left_elbow_pivot = Node3D.new()
	left_elbow_pivot.name = "LeftElbowPivot"
	left_elbow_pivot.position = Vector3(0.0, -ARM_UPPER_LEN, 0.0)
	left_arm_pivot.add_child(left_elbow_pivot)
	_left_farm_mi = _make_avatar_mesh_node("LeftForearmMesh")
	left_elbow_pivot.add_child(_left_farm_mi)

	# Braço direito
	right_arm_pivot = Node3D.new()
	right_arm_pivot.name = "RightArmPivot"
	right_arm_pivot.position = SHOULDER_LOCAL_R
	torso_pivot.add_child(right_arm_pivot)
	_right_uarm_mi = _make_avatar_mesh_node("RightUpperArmMesh")
	right_arm_pivot.add_child(_right_uarm_mi)

	right_elbow_pivot = Node3D.new()
	right_elbow_pivot.name = "RightElbowPivot"
	right_elbow_pivot.position = Vector3(0.0, -ARM_UPPER_LEN, 0.0)
	right_arm_pivot.add_child(right_elbow_pivot)
	_right_farm_mi = _make_avatar_mesh_node("RightForearmMesh")
	right_elbow_pivot.add_child(_right_farm_mi)

	# Perna esquerda
	left_leg_pivot = Node3D.new()
	left_leg_pivot.name = "LeftLegPivot"
	left_leg_pivot.position = Vector3(-0.12, HIP_Y, 0.0)
	add_child(left_leg_pivot)
	_left_thigh_mi = _make_avatar_mesh_node("LeftThighMesh")
	left_leg_pivot.add_child(_left_thigh_mi)

	left_knee_pivot = Node3D.new()
	left_knee_pivot.name = "LeftKneePivot"
	left_knee_pivot.position = Vector3(0.0, -LEG_UPPER_LEN, 0.0)
	left_leg_pivot.add_child(left_knee_pivot)
	_left_shin_mi = _make_avatar_mesh_node("LeftShinBootMesh")
	left_knee_pivot.add_child(_left_shin_mi)

	# Perna direita
	right_leg_pivot = Node3D.new()
	right_leg_pivot.name = "RightLegPivot"
	right_leg_pivot.position = Vector3(0.12, HIP_Y, 0.0)
	add_child(right_leg_pivot)
	_right_thigh_mi = _make_avatar_mesh_node("RightThighMesh")
	right_leg_pivot.add_child(_right_thigh_mi)

	right_knee_pivot = Node3D.new()
	right_knee_pivot.name = "RightKneePivot"
	right_knee_pivot.position = Vector3(0.0, -LEG_UPPER_LEN, 0.0)
	right_leg_pivot.add_child(right_knee_pivot)
	_right_shin_mi = _make_avatar_mesh_node("RightShinBootMesh")
	right_knee_pivot.add_child(_right_shin_mi)


func _make_avatar_mesh_node(node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.layers = PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi
