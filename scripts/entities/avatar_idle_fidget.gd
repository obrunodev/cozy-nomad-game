class_name AvatarIdleFidget
extends RefCounted
## Gerencia animações procedurais aleatórias quando o personagem está parado a pé
## (espreguiçar, coçar a cabeça, olhar ao redor, ajeitar a mochila e relaxar ombros).

enum FidgetKind {
	NONE = 0,
	STRETCH = 1,
	SCRATCH_HEAD = 2,
	LOOK_AROUND = 3,
	ADJUST_BACKPACK = 4,
	ROLL_SHOULDERS = 5,
}

const MIN_IDLE_DELAY: float = 5.0
const MAX_IDLE_DELAY: float = 9.5
const INTERRUPT_FADE_RATE: float = 7.0


class FidgetPose:
	var active: bool = false
	var weight: float = 0.0
	var torso_pos_offset: Vector3 = Vector3.ZERO
	var torso_rot_offset: Vector3 = Vector3.ZERO
	var head_rot_offset: Vector3 = Vector3.ZERO
	var backpack_y_offset: float = 0.0
	var use_left_arm_euler: bool = false
	var left_arm_euler: Vector3 = Vector3.ZERO
	var left_elbow_euler: Vector3 = Vector3.ZERO
	var use_right_arm_euler: bool = false
	var right_arm_euler: Vector3 = Vector3.ZERO
	var right_elbow_euler: Vector3 = Vector3.ZERO
	var use_left_arm_ik: bool = false
	var left_hand_target: Vector3 = Vector3.ZERO
	var left_arm_pole: Vector3 = Vector3.ZERO
	var use_right_arm_ik: bool = false
	var right_hand_target: Vector3 = Vector3.ZERO
	var right_arm_pole: Vector3 = Vector3.ZERO


var current_kind: FidgetKind = FidgetKind.NONE
var _last_kind: FidgetKind = FidgetKind.NONE
var _elapsed: float = 0.0
var _duration: float = 3.2
var _still_timer: float = 0.0
var _next_delay: float = 6.2
var _active_weight: float = 0.0
var _interrupting: bool = false
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init() -> void:
	_rng.randomize()
	_next_delay = _rng.randf_range(MIN_IDLE_DELAY, MAX_IDLE_DELAY)


func reset() -> void:
	current_kind = FidgetKind.NONE
	_elapsed = 0.0
	_still_timer = 0.0
	_active_weight = 0.0
	_interrupting = false
	_next_delay = _rng.randf_range(MIN_IDLE_DELAY, MAX_IDLE_DELAY)


## Força uma animação específica (útil para testes automatizados e fotos de validação).
func trigger_fidget(kind: FidgetKind, start_time: float = 0.0) -> void:
	if kind == FidgetKind.NONE:
		reset()
		return
	current_kind = kind
	_last_kind = kind
	_duration = _duration_for(kind)
	_elapsed = clampf(start_time, 0.0, maxf(_duration - 0.05, 0.0))
	_active_weight = 1.0
	_interrupting = false
	_still_timer = 0.0


## Avança o estado das animações ociosas e devolve os ajustes procedurais para o rig.
func step(delta: float, is_still_on_floor: bool) -> FidgetPose:
	var pose := FidgetPose.new()

	if not is_still_on_floor:
		_still_timer = 0.0
		if current_kind != FidgetKind.NONE:
			_interrupting = true
	else:
		if current_kind == FidgetKind.NONE:
			_still_timer += delta
			if _still_timer >= _next_delay:
				_start_random_fidget()

	if current_kind == FidgetKind.NONE:
		return pose

	if _interrupting:
		_active_weight = maxf(0.0, _active_weight - delta * INTERRUPT_FADE_RATE)
		if _active_weight <= 0.001:
			reset()
			return pose
	else:
		_active_weight = minf(1.0, _active_weight + delta * 6.0)
		_elapsed += delta
		if _elapsed >= _duration:
			current_kind = FidgetKind.NONE
			_elapsed = 0.0
			_still_timer = 0.0
			_active_weight = 0.0
			_next_delay = _rng.randf_range(MIN_IDLE_DELAY, MAX_IDLE_DELAY)
			return pose

	_evaluate_pose(current_kind, _elapsed, _duration, _active_weight, pose)
	return pose


func _start_random_fidget() -> void:
	var options: Array[FidgetKind] = [
		FidgetKind.STRETCH,
		FidgetKind.SCRATCH_HEAD,
		FidgetKind.LOOK_AROUND,
		FidgetKind.ADJUST_BACKPACK,
		FidgetKind.ROLL_SHOULDERS,
	]
	if _last_kind != FidgetKind.NONE and options.size() > 1:
		options.erase(_last_kind)
	var chosen: FidgetKind = options[_rng.randi_range(0, options.size() - 1)]
	trigger_fidget(chosen, 0.0)


func _duration_for(kind: FidgetKind) -> float:
	match kind:
		FidgetKind.STRETCH:
			return 3.8
		FidgetKind.SCRATCH_HEAD:
			return 3.2
		FidgetKind.LOOK_AROUND:
			return 3.8
		FidgetKind.ADJUST_BACKPACK:
			return 3.0
		FidgetKind.ROLL_SHOULDERS:
			return 3.0
		_:
			return 3.0


func _evaluate_pose(kind: FidgetKind, t: float, dur: float, active_w: float, pose: FidgetPose) -> void:
	pose.active = true
	match kind:
		FidgetKind.STRETCH:
			_eval_stretch(t, dur, active_w, pose)
		FidgetKind.SCRATCH_HEAD:
			_eval_scratch_head(t, dur, active_w, pose)
		FidgetKind.LOOK_AROUND:
			_eval_look_around(t, dur, active_w, pose)
		FidgetKind.ADJUST_BACKPACK:
			_eval_adjust_backpack(t, dur, active_w, pose)
		FidgetKind.ROLL_SHOULDERS:
			_eval_roll_shoulders(t, dur, active_w, pose)


func _eval_stretch(t: float, dur: float, active_w: float, pose: FidgetPose) -> void:
	var env: float = _envelope(t, dur, 0.78, 0.72) * active_w
	var peak: float = sin(clampf((t - 0.52) / maxf(dur - 1.15, 0.5), 0.0, 1.0) * PI) * active_w
	pose.weight = env
	pose.torso_pos_offset = Vector3(0.0, 0.024 * env + 0.012 * peak, 0.0)
	pose.torso_rot_offset = Vector3(0.15 * peak, 0.0, sin(t * 2.4) * 0.032 * peak)
	pose.head_rot_offset = Vector3(0.24 * peak, sin(t * 1.7) * 0.07 * peak, 0.0)

	var arm_up: float = 2.66 * env + 0.14 * peak
	var arm_out: float = 0.36 * env + 0.08 * peak
	var elbow_soft: float = 0.30 * env + 0.14 * (1.0 - peak) * env
	pose.use_left_arm_euler = true
	pose.left_arm_euler = Vector3(arm_up, 0.0, -arm_out)
	pose.left_elbow_euler = Vector3(elbow_soft, 0.0, 0.0)
	pose.use_right_arm_euler = true
	pose.right_arm_euler = Vector3(arm_up, 0.0, arm_out)
	pose.right_elbow_euler = Vector3(elbow_soft, 0.0, 0.0)


func _eval_scratch_head(t: float, dur: float, active_w: float, pose: FidgetPose) -> void:
	var env: float = _envelope(t, dur, 0.56, 0.56) * active_w
	var scratch_w: float = _envelope(t, dur, 0.72, 0.72) * active_w
	var osc: float = sin((t - 0.65) * 16.5) * scratch_w
	var osc_z: float = cos((t - 0.65) * 16.5) * scratch_w

	pose.weight = env
	pose.torso_rot_offset = Vector3(0.02 * env, -0.09 * env, 0.03 * env)
	pose.head_rot_offset = Vector3(-0.11 * env + osc * 0.035, -0.14 * env, 0.15 * env)

	var rest_r := Vector3(0.32, 0.02, -0.02)
	var mid_r := Vector3(0.74, 0.56, -0.32)
	var head_r := Vector3(0.19, 0.87 + osc * 0.026, 0.03 + osc_z * 0.022)
	pose.use_right_arm_ik = true
	pose.right_hand_target = _quad_bezier(rest_r, mid_r, head_r, env)
	pose.right_arm_pole = Vector3(0.88, 0.12, -0.45).normalized()

	pose.use_left_arm_euler = true
	pose.left_arm_euler = Vector3(0.08 * env, 0.0, -0.15 * env)
	pose.left_elbow_euler = Vector3(0.28 * env, 0.0, 0.0)


func _eval_look_around(t: float, dur: float, active_w: float, pose: FidgetPose) -> void:
	var env: float = _envelope(t, dur, 0.52, 0.56) * active_w
	var phase: float = clampf(t / maxf(dur, 0.1), 0.0, 1.0)
	var look_yaw: float = sin(phase * TAU) * 0.64 * env
	var look_pitch: float = (0.08 + 0.06 * sin(phase * PI * 3.0)) * env

	pose.weight = env
	pose.torso_rot_offset = Vector3(0.02 * env, look_yaw * 0.28, -look_yaw * 0.06)
	pose.head_rot_offset = Vector3(look_pitch, look_yaw * 0.86, -look_yaw * 0.10)

	pose.use_left_arm_euler = true
	pose.left_arm_euler = Vector3(0.06 * env, 0.0, -0.12 * env)
	pose.left_elbow_euler = Vector3(0.22 * env, 0.0, 0.0)
	pose.use_right_arm_euler = true
	pose.right_arm_euler = Vector3(0.06 * env, 0.0, 0.12 * env)
	pose.right_elbow_euler = Vector3(0.22 * env, 0.0, 0.0)


func _eval_adjust_backpack(t: float, dur: float, active_w: float, pose: FidgetPose) -> void:
	var env: float = _envelope(t, dur, 0.48, 0.48) * active_w
	var tug_w: float = _envelope(t, dur, 0.66, 0.66) * active_w
	var tug: float = maxf(0.0, sin((t - 0.58) * 7.2)) * tug_w

	pose.weight = env
	pose.torso_pos_offset = Vector3(0.0, 0.018 * tug, 0.0)
	pose.torso_rot_offset = Vector3(-0.04 * env + 0.05 * tug, 0.0, 0.0)
	pose.head_rot_offset = Vector3(-0.06 * env - 0.05 * tug, 0.0, 0.0)
	pose.backpack_y_offset = 0.036 * tug

	pose.use_left_arm_ik = true
	pose.left_hand_target = _quad_bezier(
		Vector3(-0.32, 0.02, -0.02),
		Vector3(-0.48, 0.28, -0.30),
		Vector3(-0.19, 0.39 + 0.045 * tug, -0.17),
		env
	)
	pose.left_arm_pole = Vector3(-0.72, -0.58, 0.38).normalized()

	pose.use_right_arm_ik = true
	pose.right_hand_target = _quad_bezier(
		Vector3(0.32, 0.02, -0.02),
		Vector3(0.48, 0.28, -0.30),
		Vector3(0.19, 0.39 + 0.045 * tug, -0.17),
		env
	)
	pose.right_arm_pole = Vector3(0.72, -0.58, 0.38).normalized()


func _eval_roll_shoulders(t: float, dur: float, active_w: float, pose: FidgetPose) -> void:
	var env: float = _envelope(t, dur, 0.45, 0.45) * active_w
	var p: float = clampf(t / maxf(dur, 0.1), 0.0, 1.0)
	var roll_wave: float = sin(p * TAU * 2.0)

	pose.weight = env
	pose.torso_pos_offset = Vector3(0.0, 0.013 * roll_wave * env, 0.0)
	pose.torso_rot_offset = Vector3(0.03 * roll_wave * env, 0.0, sin(p * TAU) * 0.04 * env)
	pose.head_rot_offset = Vector3(
		-absf(cos(p * TAU)) * 0.11 * env,
		sin(p * TAU) * 0.15 * env,
		sin(p * TAU) * 0.26 * env
	)

	var arm_x: float = roll_wave * 0.15 * env
	var arm_z: float = (0.15 + 0.08 * roll_wave) * env
	pose.use_left_arm_euler = true
	pose.left_arm_euler = Vector3(arm_x, 0.0, -arm_z)
	pose.left_elbow_euler = Vector3(0.36 * env, 0.0, 0.0)
	pose.use_right_arm_euler = true
	pose.right_arm_euler = Vector3(arm_x, 0.0, arm_z)
	pose.right_elbow_euler = Vector3(0.36 * env, 0.0, 0.0)


func _envelope(t: float, dur: float, fade_in: float, fade_out: float) -> float:
	var a: float = _smooth01(t / maxf(fade_in, 0.01))
	var b: float = _smooth01((dur - t) / maxf(fade_out, 0.01))
	return minf(a, b)


func _smooth01(x: float) -> float:
	var c: float = clampf(x, 0.0, 1.0)
	return c * c * (3.0 - 2.0 * c)


func _quad_bezier(p0: Vector3, p1: Vector3, p2: Vector3, t: float) -> Vector3:
	var u: float = 1.0 - t
	return p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t)
