class_name PlayerLocomotionHelper
extends RefCounted
## Gerencia a física e o ritmo da locomoção a pé: suavização independente de framerate
## (aceleração, frenagem e controle aéreo), coyote time, jump buffer, queda mais firme,
## giro em 3ª pessoa calibrado e projeção de inclinação do solo (ground_pitch).

const CAMERA_MODE_SPEED_MULT: float = 0.55
const GROUND_ACCEL_RATE: float = 13.0
const GROUND_BRAKE_RATE: float = 16.0
const AIR_CONTROL_RATE: float = 4.0
const AIR_DRAG_RATE: float = 1.6
const COYOTE_TIME: float = 0.11
const JUMP_BUFFER_TIME: float = 0.12
const FALL_GRAVITY_MULT: float = 1.22
const TURN_RATE_IDLE: float = 14.5
const TURN_RATE_WALK: float = 11.5
const TURN_RATE_SPRINT: float = 9.0
const TURN_RATE_AIR: float = 6.0
const MAX_GROUND_PITCH_RAD: float = 0.733038 # ~42 graus

var coyote_timer: float = 0.0
var jump_buffer_timer: float = 0.0
var ground_pitch: float = 0.0
var is_sprinting: bool = false
var _was_on_floor: bool = true
var _prev_vy: float = 0.0
var _prev_sim_hop: bool = false


func reset() -> void:
	coyote_timer = 0.0
	jump_buffer_timer = 0.0
	ground_pitch = 0.0
	is_sprinting = false
	_was_on_floor = true
	_prev_vy = 0.0
	_prev_sim_hop = false


func sync_floor_state(on_floor: bool, vy: float) -> void:
	_was_on_floor = on_floor
	_prev_vy = vy


## Executa um passo físico completo a pé (compartilhado entre ON_FOOT e CAMERA_MODE).
func step_on_foot(player: PlayerController, delta: float) -> void:
	var menu_locked: bool = player.has_open_ui_menu()
	var is_cam_mode: bool = (player.current_state == PlayerController.PlayerState.CAMERA_MODE)
	var move_in: Vector2 = Vector2.ZERO if menu_locked else player._read_move_input()
	var raw_sprint: bool = false if menu_locked else (
		player._sim_sprint if player._sim_active else Input.is_action_pressed(&"sprint")
	)
	var speed_mult: float = CAMERA_MODE_SPEED_MULT if is_cam_mode else 1.0
	var speed: float = (
		(PlayerController.SPRINT_SPEED if raw_sprint else PlayerController.WALK_SPEED)
		* player.needs.movement_speed_multiplier()
		* speed_mult
	)
	is_sprinting = raw_sprint and not is_cam_mode and move_in.length_squared() > 0.01

	var can_jump: bool = not is_cam_mode and not menu_locked
	var jump_just_pressed: bool = _consume_jump_pressed(player, can_jump)

	var move_yaw: float = player.tripod_move_yaw if player.tripod_move_active else player.get_aim_yaw()
	var cam_basis := Basis(Vector3.UP, move_yaw)
	var wish_dir: Vector3 = cam_basis.x * move_in.x + (-cam_basis.z) * move_in.y
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 1.0:
		wish_dir = wish_dir.normalized()

	var horiz_speed: float = Vector2(player.velocity.x, player.velocity.z).length()
	_update_facing(player, delta, wish_dir, horiz_speed, raw_sprint)

	var was_floor: bool = player.is_on_floor()
	var horiz_rate: float = compute_horizontal_rate(
		was_floor, Vector2(player.velocity.x, player.velocity.z), Vector2(wish_dir.x, wish_dir.z)
	)
	var horiz_alpha: float = 1.0 - exp(-horiz_rate * delta)
	player.velocity.x = lerpf(player.velocity.x, wish_dir.x * speed, horiz_alpha)
	player.velocity.z = lerpf(player.velocity.z, wish_dir.z * speed, horiz_alpha)

	if was_floor:
		coyote_timer = COYOTE_TIME
	if jump_just_pressed:
		jump_buffer_timer = JUMP_BUFFER_TIME

	var jumped: bool = false
	if can_jump and jump_buffer_timer > 0.0 and coyote_timer > 0.0:
		player.velocity.y = PlayerController.JUMP_VELOCITY
		coyote_timer = 0.0
		jump_buffer_timer = 0.0
		jumped = true
	elif not was_floor:
		var grav_mult: float = FALL_GRAVITY_MULT if player.velocity.y < 0.0 else 1.0
		player.velocity.y -= PlayerController.GRAVITY * grav_mult * delta

	if not was_floor and coyote_timer > 0.0:
		coyote_timer = maxf(0.0, coyote_timer - delta)
	if not jump_just_pressed and jump_buffer_timer > 0.0:
		jump_buffer_timer = maxf(0.0, jump_buffer_timer - delta)

	var wish_vel_xz := Vector3(player.velocity.x, 0.0, player.velocity.z)
	player.move_and_slide()

	if was_floor and not jumped and wish_dir.length_squared() > 0.04:
		var climbed: float = StepClimbHelper.try_step_up(
			player, wish_vel_xz, delta, PlayerController.MAX_STEP_HEIGHT, 0.18
		)
		if climbed > 0.0:
			player._step_smooth_y = clampf(player._step_smooth_y - climbed, -0.30, 0.0)

	var on_floor_now: bool = player.is_on_floor()
	if on_floor_now and not _was_on_floor and _prev_vy < -2.4:
		player.notify_foot_landing(_prev_vy)
	_was_on_floor = on_floor_now
	_prev_vy = player.velocity.y

	var target_pitch: float = compute_raw_ground_pitch(
		on_floor_now, player.get_floor_normal(), player._facing_yaw
	)
	var pitch_rate: float = 12.0 if on_floor_now else 8.0
	ground_pitch = lerpf(ground_pitch, target_pitch, 1.0 - exp(-pitch_rate * delta))

	if player.avatar_rig != null:
		player.avatar_rig.update_on_foot(
			delta,
			Vector2(player.velocity.x, player.velocity.z).length(),
			player.velocity.y,
			on_floor_now,
			raw_sprint and not is_cam_mode,
			player.camera_rig.pitch,
			player._turn_rate,
			player.is_third_person,
			ground_pitch
		)

	if player.interaction != null and player.camera != null and not menu_locked:
		player.interaction.update_target(
			player, player.camera_pivot.global_position, -player.camera.global_transform.basis.z
		)

	player._step_needs(delta, &"walking" if wish_dir.length_squared() > 0.04 else &"idle")


## Calcula taxa de suavização horizontal: aceleração, frenagem firme ou controle aéreo reduzido.
static func compute_horizontal_rate(on_floor: bool, vel_xz: Vector2, wish_xz: Vector2) -> float:
	if not on_floor:
		return AIR_CONTROL_RATE if wish_xz.length_squared() > 0.01 else AIR_DRAG_RATE
	if wish_xz.length_squared() <= 0.01:
		return GROUND_BRAKE_RATE
	if vel_xz.length_squared() > 0.25 and vel_xz.normalized().dot(wish_xz.normalized()) < -0.15:
		return GROUND_BRAKE_RATE
	return GROUND_ACCEL_RATE


## Projeta a normal do chão no eixo frente/trás real do personagem (subida > 0, descida < 0).
static func compute_raw_ground_pitch(on_floor: bool, floor_normal: Vector3, facing_yaw: float) -> float:
	if not on_floor:
		return 0.0
	var char_forward: Vector3 = -Basis(Vector3.UP, facing_yaw).z
	var raw: float = atan2(-floor_normal.dot(char_forward), maxf(floor_normal.y, 0.05))
	return clampf(raw, -MAX_GROUND_PITCH_RAD, MAX_GROUND_PITCH_RAD)


static func compute_turn_rate(on_floor: bool, horiz_speed: float, sprinting: bool) -> float:
	if not on_floor:
		return TURN_RATE_AIR
	if horiz_speed < 1.0:
		return TURN_RATE_IDLE
	if sprinting or horiz_speed > PlayerController.WALK_SPEED + 0.4:
		return TURN_RATE_SPRINT
	return TURN_RATE_WALK


func _consume_jump_pressed(player: PlayerController, can_jump: bool) -> bool:
	var sim_active: bool = player._sim_active
	var sim_hop: bool = player._sim_hop if sim_active else false
	var pressed: bool = false
	if can_jump:
		pressed = (sim_hop and not _prev_sim_hop) if sim_active else Input.is_action_just_pressed(&"jump")
	_prev_sim_hop = sim_hop if sim_active else false
	return pressed


func _update_facing(
	player: PlayerController, delta: float, wish_dir: Vector3, horiz_speed: float, raw_sprint: bool
) -> void:
	if player.current_state == PlayerController.PlayerState.ON_FOOT and (player.is_third_person or player.tripod_move_active):
		if wish_dir.length_squared() > 0.01:
			var target_facing: float = atan2(-wish_dir.x, -wish_dir.z)
			var prev_facing: float = player._facing_yaw
			var turn_k: float = compute_turn_rate(player.is_on_floor(), horiz_speed, raw_sprint)
			player._facing_yaw = wrapf(lerp_angle(player._facing_yaw, target_facing, 1.0 - exp(-turn_k * delta)), -PI, PI)
			var raw_rate: float = angle_difference(prev_facing, player._facing_yaw) / maxf(delta, 0.001)
			player._turn_rate = lerpf(player._turn_rate, clampf(raw_rate, -6.5, 6.5), 1.0 - exp(-14.0 * delta))
		else:
			player._turn_rate = lerpf(player._turn_rate, 0.0, 1.0 - exp(-12.0 * delta))
		player.rotation.y = player._facing_yaw
		player.camera_rig.orbit_yaw = wrapf(player._yaw - player._facing_yaw, -PI, PI)
	else:
		player._facing_yaw = player._yaw
		player._turn_rate = 0.0
		player.rotation.y = player._facing_yaw
		player.camera_rig.orbit_yaw = 0.0
