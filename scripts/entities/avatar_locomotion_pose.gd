class_name AvatarLocomotionPose
extends RefCounted
## Calcula e aplica a postura procedural a pé do avatar: marcha adaptativa em subidas/descidas
## (ground_pitch_rad), transição contínua chão <-> ar (_air_blend + grace timer),
## pouso elástico e postura idle relaxada preservando os fidgets de AvatarIdleFidget.

const AIR_GRACE_TIME: float = 0.08
const MAX_SLOPE_NORM_RAD: float = 0.488692 # ~28 graus

var _smooth_move_blend: float = 0.0
var _smooth_sprint_blend: float = 0.0
var _air_blend: float = 0.0
var _air_grace_timer: float = AIR_GRACE_TIME
var _land_dip: float = 0.0
var _land_dip_vel: float = 0.0
var _was_on_floor: bool = true
var _prev_vy: float = 0.0
var _last_step_half: int = 0


func reset() -> void:
	_smooth_move_blend = 0.0
	_smooth_sprint_blend = 0.0
	_air_blend = 0.0
	_air_grace_timer = AIR_GRACE_TIME
	_land_dip = 0.0
	_land_dip_vel = 0.0
	_was_on_floor = true
	_prev_vy = 0.0
	_last_step_half = 0


func get_air_blend() -> float:
	return _air_blend


## Atualiza pivôs do rig a pé com adaptação ao relevo e blend suave entre chão e ar.
func update_on_foot(
	rig: PlayerAvatarRig,
	delta: float,
	horiz_speed: float,
	vertical_vel: float,
	on_floor: bool,
	is_sprinting: bool,
	look_pitch_rad: float,
	turn_rate_rad: float,
	is_third_person: bool,
	ground_pitch_rad: float
) -> void:
	rig.transform = Transform3D.IDENTITY

	if on_floor and not _was_on_floor and _prev_vy < -1.8:
		var impact: float = clampf(-_prev_vy / 11.0, 0.12, 0.95)
		_land_dip = maxf(_land_dip, impact * 0.11)
		_land_dip_vel = 0.0
	_was_on_floor = on_floor
	_prev_vy = vertical_vel

	var spring_dt: float = minf(delta, 0.04)
	_land_dip_vel += (-_land_dip * 110.0 - _land_dip_vel * 16.0) * spring_dt
	_land_dip = clampf(_land_dip + _land_dip_vel * spring_dt, -0.02, 0.14)

	# Grace timer curto evita snap aéreo em micro-irregularidades de descida
	if on_floor:
		_air_grace_timer = AIR_GRACE_TIME
	elif vertical_vel > 2.4:
		_air_grace_timer = 0.0
	else:
		_air_grace_timer = maxf(0.0, _air_grace_timer - delta)

	var target_air: float = 0.0 if (on_floor or _air_grace_timer > 0.0) else 1.0
	var air_rate: float = 16.0 if target_air < _air_blend else 11.0
	_air_blend = lerpf(_air_blend, target_air, 1.0 - exp(-air_rate * delta))

	rig.idle_time += delta
	var blend_t: float = 1.0 - exp(-12.0 * delta)
	_smooth_move_blend = lerpf(_smooth_move_blend, clampf(horiz_speed / 3.8, 0.0, 1.0), blend_t)
	var target_sprint: float = clampf((horiz_speed - 4.4) / 2.6, 0.0, 1.0) if is_sprinting else 0.0
	_smooth_sprint_blend = lerpf(_smooth_sprint_blend, target_sprint, blend_t)

	var move_blend: float = _smooth_move_blend
	var sprint_blend: float = _smooth_sprint_blend
	var idle_w: float = clampf(1.0 - move_blend, 0.0, 1.0) * (1.0 - _air_blend)
	var up_t: float = clampf(ground_pitch_rad / MAX_SLOPE_NORM_RAD, 0.0, 1.0) * (1.0 - _air_blend)
	var down_t: float = clampf(-ground_pitch_rad / MAX_SLOPE_NORM_RAD, 0.0, 1.0) * (1.0 - _air_blend)

	_step_gait_phase(rig, delta, horiz_speed, on_floor, up_t, down_t)
	var fidget: AvatarIdleFidget.FidgetPose = rig.idle_fidget.step(delta, on_floor and horiz_speed < 0.18)

	var s: float = sin(rig.gait_phase)
	var c: float = cos(rig.gait_phase)
	var breathe: float = sin(rig.idle_time * 2.2)

	var leg_amp: float = lerpf(0.54, 0.88, sprint_blend) * move_blend * (1.0 - 0.18 * down_t) * (1.0 - 0.06 * up_t)
	var arm_amp: float = lerpf(0.46, 0.86, sprint_blend) * move_blend * (1.0 - 0.12 * down_t)
	var bob_amp: float = lerpf(0.024, 0.050, sprint_blend) * move_blend
	var slope_hip_drop: float = 0.072 * up_t + 0.044 * down_t

	var walk_bob: float = (0.55 - absf(s)) * bob_amp * (1.0 - _air_blend)
	var torso_bob: float = walk_bob + breathe * 0.008 * (1.0 - move_blend * 0.65) - _land_dip - slope_hip_drop
	var hip_sway_x: float = -c * 0.015 * move_blend * (1.0 - _air_blend)
	var bank_gain: float = lerpf(0.034, 0.054, sprint_blend)
	var bank_max: float = lerpf(0.11, 0.19, sprint_blend)
	var turn_bank: float = clampf(turn_rate_rad * bank_gain, -bank_max, bank_max) * move_blend * (1.0 - _air_blend * 0.65)

	_apply_torso_and_head(
		rig, s, c, breathe, move_blend, sprint_blend, idle_w, up_t, down_t,
		torso_bob, hip_sway_x, turn_bank, look_pitch_rad, turn_rate_rad, vertical_vel, is_third_person, fidget
	)
	_apply_legs(rig, s, move_blend, sprint_blend, idle_w, up_t, down_t, hip_sway_x, slope_hip_drop, leg_amp, vertical_vel)
	_apply_arms(rig, s, breathe, move_blend, sprint_blend, idle_w, up_t, down_t, arm_amp, fidget)
	rig.apply_backpack_lag(delta, torso_bob, move_blend, sprint_blend, fidget.backpack_y_offset)


func _step_gait_phase(
	rig: PlayerAvatarRig, delta: float, horiz_speed: float, on_floor: bool, up_t: float, down_t: float
) -> void:
	var grounded_stride: bool = (on_floor or _air_grace_timer > 0.0) and horiz_speed > 0.22
	if grounded_stride:
		var stride_freq: float = lerpf(5.6, 9.6, clampf(horiz_speed / 7.0, 0.0, 1.0)) * (1.0 + 0.08 * down_t - 0.05 * up_t)
		rig.gait_phase += delta * stride_freq
		if on_floor:
			var cur_half: int = int(floorf((rig.gait_phase - PI * 0.5) / PI))
			if cur_half != _last_step_half:
				_last_step_half = cur_half
				rig.footstep_triggered.emit((cur_half % 2) == 0, clampf(horiz_speed / 7.0, 0.25, 1.0))
	else:
		var nearest_pi: float = roundf(rig.gait_phase / PI) * PI
		rig.gait_phase = lerpf(rig.gait_phase, nearest_pi, 1.0 - exp(-9.0 * delta))
		_last_step_half = int(floorf((rig.gait_phase - PI * 0.5) / PI))


func _apply_torso_and_head(
	rig: PlayerAvatarRig,
	s: float,
	c: float,
	breathe: float,
	move_blend: float,
	sprint_blend: float,
	idle_w: float,
	up_t: float,
	down_t: float,
	torso_bob: float,
	hip_sway_x: float,
	turn_bank: float,
	look_pitch_rad: float,
	turn_rate_rad: float,
	vertical_vel: float,
	is_third_person: bool,
	fidget: AvatarIdleFidget.FidgetPose
) -> void:
	var g_lean: float = -0.05 * move_blend - 0.12 * sprint_blend - 0.01 * idle_w
	g_lean -= 0.26 * up_t * (0.35 + 0.65 * move_blend)
	g_lean += 0.18 * down_t * (0.40 + 0.60 * move_blend) + 0.07 * down_t * sprint_blend

	var g_yaw: float = -s * 0.085 * move_blend + 0.024 * idle_w
	var g_roll: float = c * 0.028 * move_blend + turn_bank - 0.014 * idle_w
	var a_lean: float = -0.08 + clampf(vertical_vel * 0.015, -0.06, 0.06)

	var torso_x: float = lerpf(g_lean, a_lean, _air_blend) - _land_dip * 0.7
	var torso_y: float = lerpf(g_yaw, 0.0, _air_blend)
	var torso_z: float = lerpf(g_roll, turn_bank * 0.35, _air_blend)

	rig.torso_pivot.position = Vector3(hip_sway_x, PlayerAvatarRig.HIP_Y + torso_bob, 0.0) + fidget.torso_pos_offset
	rig.torso_pivot.rotation = Vector3(torso_x, torso_y, torso_z) + fidget.torso_rot_offset

	var head_p: float = 0.0 if is_third_person else clampf(look_pitch_rad * 0.45, deg_to_rad(-28.0), deg_to_rad(28.0))
	var turn_glance: float = clampf(turn_rate_rad * 0.082, -0.34, 0.34) * move_blend
	rig.head_pivot.rotation = Vector3(
		head_p - rig.torso_pivot.rotation.x * 0.55,
		-torso_y * 0.65 + turn_glance,
		breathe * 0.014 - turn_bank * 0.4
	) + fidget.head_rot_offset


func _apply_legs(
	rig: PlayerAvatarRig,
	s: float,
	move_blend: float,
	sprint_blend: float,
	idle_w: float,
	up_t: float,
	down_t: float,
	hip_sway_x: float,
	slope_hip_drop: float,
	leg_amp: float,
	vertical_vel: float
) -> void:
	var leg_y: float = PlayerAvatarRig.HIP_Y - _land_dip * 0.85 - slope_hip_drop * 0.90
	rig.left_leg_pivot.position = Vector3(-0.12 + hip_sway_x * 0.5, leg_y, 0.0)
	rig.right_leg_pivot.position = Vector3(0.12 + hip_sway_x * 0.5, leg_y, 0.0)

	var swing_c: float = cos(rig.gait_phase - 0.25)
	var up_bias: float = 0.12 * up_t * move_blend
	var down_bias: float = 0.08 * down_t * move_blend
	var g_l_hip: float = s * leg_amp + up_bias + maxf(0.0, s) * 0.14 * up_t + down_bias + 0.03 * idle_w + _land_dip * 2.4
	var g_r_hip: float = -s * leg_amp + up_bias + maxf(0.0, -s) * 0.14 * up_t + down_bias - 0.01 * idle_w + _land_dip * 2.4

	var knee_gain: float = (0.68 + 0.42 * sprint_blend + 0.56 * up_t) * move_blend
	var stance_ease: float = 0.07 * move_blend + 0.18 * up_t + 0.26 * down_t
	var g_l_knee: float = (
		-maxf(0.0, swing_c) * knee_gain
		- maxf(0.0, -s) * 0.28 * down_t * move_blend
		- stance_ease
		- 0.06 * idle_w
		- _land_dip * 4.5
	)
	var g_r_knee: float = (
		-maxf(0.0, -swing_c) * knee_gain
		- maxf(0.0, s) * 0.28 * down_t * move_blend
		- stance_ease
		- 0.04 * idle_w
		- _land_dip * 4.5
	)

	var air_tuck: float = clampf(0.35 + vertical_vel * 0.04, 0.10, 0.65)
	var a_l_hip: float = 0.45 * air_tuck
	var a_r_hip: float = -0.18 * air_tuck
	var a_l_knee: float = -0.82 * air_tuck
	var a_r_knee: float = -0.48 * air_tuck

	rig.left_leg_pivot.rotation = Vector3(lerpf(g_l_hip, a_l_hip, _air_blend), 0.0, 0.0)
	rig.right_leg_pivot.rotation = Vector3(lerpf(g_r_hip, a_r_hip, _air_blend), 0.0, 0.0)
	rig.left_knee_pivot.rotation = Vector3(clampf(lerpf(g_l_knee, a_l_knee, _air_blend), -1.45, 0.0), 0.0, 0.0)
	rig.right_knee_pivot.rotation = Vector3(clampf(lerpf(g_r_knee, a_r_knee, _air_blend), -1.45, 0.0), 0.0, 0.0)


func _apply_arms(
	rig: PlayerAvatarRig,
	s: float,
	breathe: float,
	move_blend: float,
	sprint_blend: float,
	idle_w: float,
	up_t: float,
	down_t: float,
	arm_amp: float,
	fidget: AvatarIdleFidget.FidgetPose
) -> void:
	rig.left_arm_pivot.position = PlayerAvatarRig.SHOULDER_LOCAL_L
	rig.right_arm_pivot.position = PlayerAvatarRig.SHOULDER_LOCAL_R

	var idle_sway: float = breathe * 0.032
	var l_arm_x: float = -s * arm_amp + (0.045 + breathe * 0.015) * idle_w
	var r_arm_x: float = s * arm_amp - (0.025 + breathe * 0.012) * idle_w
	var down_arm_out: float = 0.08 * down_t
	var l_elb_x: float = lerpf(0.18, 0.74, sprint_blend) * move_blend + maxf(0.0, l_arm_x) * 0.42 + 0.14 * idle_w + 0.16 * up_t + 0.14 * down_t
	var r_elb_x: float = lerpf(0.18, 0.74, sprint_blend) * move_blend + maxf(0.0, r_arm_x) * 0.42 + 0.11 * idle_w + 0.16 * up_t + 0.14 * down_t

	var g_l_arm := Vector3(l_arm_x, 0.0, -0.065 - idle_sway - down_arm_out)
	var g_r_arm := Vector3(r_arm_x, 0.0, 0.060 + idle_sway + down_arm_out)
	var g_l_elb := Vector3(l_elb_x, 0.0, 0.0)
	var g_r_elb := Vector3(r_elb_x, 0.0, 0.0)

	if fidget.use_left_arm_euler:
		var keep_l: float = 1.0 - clampf(fidget.weight, 0.0, 1.0)
		g_l_arm = g_l_arm * keep_l + fidget.left_arm_euler
		g_l_elb = g_l_elb * keep_l + fidget.left_elbow_euler
	if fidget.use_right_arm_euler:
		var keep_r: float = 1.0 - clampf(fidget.weight, 0.0, 1.0)
		g_r_arm = g_r_arm * keep_r + fidget.right_arm_euler
		g_r_elb = g_r_elb * keep_r + fidget.right_elbow_euler

	var a_l_arm := Vector3(0.32, 0.0, -0.42)
	var a_r_arm := Vector3(0.28, 0.0, 0.42)
	var a_elb := Vector3(0.45, 0.0, 0.0)

	rig.left_arm_pivot.basis = Basis.from_euler(g_l_arm.lerp(a_l_arm, _air_blend))
	rig.right_arm_pivot.basis = Basis.from_euler(g_r_arm.lerp(a_r_arm, _air_blend))
	rig.left_elbow_pivot.basis = Basis.from_euler(g_l_elb.lerp(a_elb, _air_blend))
	rig.right_elbow_pivot.basis = Basis.from_euler(g_r_elb.lerp(a_elb, _air_blend))

	var ik_fade: float = 1.0 - _air_blend
	if fidget.use_left_arm_ik and ik_fade > 0.01:
		AvatarIKSolver.blend_arm_ik(
			rig.left_arm_pivot, rig.left_elbow_pivot, PlayerAvatarRig.SHOULDER_LOCAL_L,
			fidget.left_hand_target, fidget.left_arm_pole,
			PlayerAvatarRig.ARM_UPPER_LEN, PlayerAvatarRig.ARM_LOWER_LEN,
			clampf(fidget.weight * 3.0, 0.0, 1.0) * ik_fade
		)
	if fidget.use_right_arm_ik and ik_fade > 0.01:
		AvatarIKSolver.blend_arm_ik(
			rig.right_arm_pivot, rig.right_elbow_pivot, PlayerAvatarRig.SHOULDER_LOCAL_R,
			fidget.right_hand_target, fidget.right_arm_pole,
			PlayerAvatarRig.ARM_UPPER_LEN, PlayerAvatarRig.ARM_LOWER_LEN,
			clampf(fidget.weight * 3.0, 0.0, 1.0) * ik_fade
		)
