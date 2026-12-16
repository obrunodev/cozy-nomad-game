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
var locomotion_pose: AvatarLocomotionPose = AvatarLocomotionPose.new()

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
var idle_time: float = 0.0
var _backpack_lag_y: float = 0.0
var _backpack_lag_pitch: float = 0.0
var _built: bool = false
var smooth_bike_pitch: float = 0.0
var _gesture_kind: StringName = &""
var _gesture_elapsed: float = 0.0
var _gesture_duration: float = 0.35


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
	smooth_bike_pitch = 0.0
	_gesture_kind = &""
	_gesture_elapsed = 0.0
	locomotion_pose.reset()
	idle_fidget.reset()


func trigger_action_gesture(kind: StringName = &"place", duration: float = 0.35) -> void:
	_gesture_kind = kind
	_gesture_elapsed = 0.0
	_gesture_duration = maxf(0.15, duration)


func is_action_gesture_active() -> bool:
	return not _gesture_kind.is_empty() and _gesture_elapsed < _gesture_duration


func get_air_blend() -> float:
	return locomotion_pose.get_air_blend()


## Atualiza animação procedural a pé (idle vivo + fidgets aleatórios, caminhada/corrida em relevo e pulo/pouso).
func update_on_foot(
	delta: float,
	horiz_speed: float,
	vertical_vel: float,
	on_floor: bool,
	is_sprinting: bool,
	look_pitch_rad: float,
	turn_rate_rad: float = 0.0,
	is_third_person: bool = false,
	ground_pitch_rad: float = 0.0
) -> void:
	if not _built:
		return
	locomotion_pose.update_on_foot(
		self, delta, horiz_speed, vertical_vel, on_floor, is_sprinting,
		look_pitch_rad, turn_rate_rad, is_third_person, ground_pitch_rad
	)
	_apply_action_gesture(delta, horiz_speed, on_floor)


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
	pedal_effort: float,
	crank_angle: float = 0.0,
	bike_pitch: float = 0.0,
	landing_squat: float = 0.0
) -> void:
	if not _built:
		return
	AvatarBikePoseHelper.update_riding_pose(
		self, delta, bike_pivot_world, seat_world, left_grip_world, right_grip_world,
		left_pedal_world, right_pedal_world, head_look_yaw, head_look_pitch,
		pedal_effort, crank_angle, bike_pitch, landing_squat
	)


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
	idle_time += delta
	var breathe: float = sin(idle_time * 1.9)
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
			apply_backpack_lag(delta, breathe * 0.005, 0.0, 0.0)


## Pose firme e relaxada de pesca na margem segurando a vara com as duas mãos.
func update_fishing(
	delta: float, rod_lift: float, look_pitch_rad: float, look_yaw_rad: float, is_third_person: bool
) -> void:
	if not _built:
		return
	idle_fidget.reset()
	transform = Transform3D.IDENTITY
	idle_time += delta
	var breathe: float = sin(idle_time * 1.8)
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
		apply_backpack_lag(delta, breathe * 0.005, 0.0, 0.0)


func get_right_hand_world_transform() -> Transform3D:
	if not _built or right_elbow_pivot == null:
		return global_transform
	return right_elbow_pivot.global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, -0.23, -0.03))


func apply_backpack_lag(
	delta: float, torso_bob: float, move_blend: float, sprint_blend: float, extra_y: float = 0.0
) -> void:
	if backpack_slot == null:
		return
	var target_y: float = -torso_bob * 0.35 + extra_y
	var target_pitch: float = -0.05 * move_blend - 0.06 * sprint_blend + absf(sin(gait_phase)) * 0.04 * move_blend
	var rate: float = 1.0 - exp(-10.0 * delta)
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


func _apply_action_gesture(delta: float, horiz_speed: float, on_floor: bool) -> void:
	if _gesture_kind.is_empty():
		return
	_gesture_elapsed += delta
	if _gesture_elapsed >= _gesture_duration:
		_gesture_kind = &""
		_gesture_elapsed = 0.0
		return
	var u: float = clampf(_gesture_elapsed / _gesture_duration, 0.0, 1.0)
	var env: float = sin(pow(u, 0.65) * PI)
	var move_att: float = lerpf(1.0, 0.52, clampf(horiz_speed / 5.0, 0.0, 1.0))
	var air_att: float = 1.0 if on_floor else (1.0 - locomotion_pose.get_air_blend() * 0.75)
	var w: float = env * move_att * air_att
	if w <= 0.002:
		return
	if _gesture_kind == &"forage":
		torso_pivot.position.y -= 0.036 * w
		torso_pivot.rotation.x -= 0.16 * w
		head_pivot.rotation.x -= 0.10 * w
		right_arm_pivot.basis = right_arm_pivot.basis * Basis.from_euler(Vector3(0.76 * w, 0.08 * w, -0.10 * w))
		right_elbow_pivot.basis = right_elbow_pivot.basis * Basis.from_euler(Vector3(0.42 * w, 0.0, 0.0))
		left_arm_pivot.basis = left_arm_pivot.basis * Basis.from_euler(Vector3(0.18 * w, 0.0, 0.0))
	else:
		torso_pivot.position.y -= 0.022 * w
		torso_pivot.rotation.x -= 0.11 * w
		head_pivot.rotation.x -= 0.08 * w
		left_arm_pivot.basis = left_arm_pivot.basis * Basis.from_euler(Vector3(0.62 * w, -0.06 * w, 0.08 * w))
		right_arm_pivot.basis = right_arm_pivot.basis * Basis.from_euler(Vector3(0.62 * w, 0.06 * w, -0.08 * w))
		left_elbow_pivot.basis = left_elbow_pivot.basis * Basis.from_euler(Vector3(0.46 * w, 0.0, 0.0))
		right_elbow_pivot.basis = right_elbow_pivot.basis * Basis.from_euler(Vector3(0.46 * w, 0.0, 0.0))


func _make_avatar_mesh_node(node_name: String) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.layers = PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	return mi
