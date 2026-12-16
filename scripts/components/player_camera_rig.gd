class_name PlayerCameraRig
extends RefCounted
## Gerencia câmera híbrida fluida do jogador: transição 1ª <-> 3ª pessoa, olhar livre em veículos
## com recentralização, amortecimento de retorno do SpringArm3D atrás de troncos e resposta dinâmica na bike.

const EYE_HEIGHT_FOOT: float = 1.56
const EYE_HEIGHT_BIKE: float = 1.62
const EYE_HEIGHT_CAR: float = 1.85
const EYE_HEIGHT_RELAX_BENCH: float = 0.82
const EYE_HEIGHT_RELAX_HAMMOCK: float = 0.56
const SPRING_LEN_FOOT: float = 3.6
const SPRING_LEN_BIKE: float = 4.4
const SPRING_LEN_CAR: float = 5.8
const SPRING_LEN_RELAX: float = 3.2
const ALL_RENDER_LAYERS: int = 1048575

var camera_pivot: Node3D = null
var camera_spring: SpringArm3D = null
var camera: Camera3D = null

var pitch: float = -0.06
var orbit_yaw: float = 0.0
var _orbit_idle_timer: float = 0.0
var _current_spring_len: float = 0.0
var _target_spring_len: float = 0.0
var _current_eye_y: float = EYE_HEIGHT_FOOT
var _target_eye_y: float = EYE_HEIGHT_FOOT
var _current_pitch_offset: float = 0.0
var _target_pitch_offset: float = 0.0
var _smoothed_cam_z: float = 0.0
var _head_bob_offset: Vector3 = Vector3.ZERO
var _current_fov_boost: float = 0.0
var _bike_landing_dip: float = 0.0
var _bike_landing_pitch: float = 0.0
var _foot_landing_dip: float = 0.0
var _foot_landing_dip_vel: float = 0.0


func setup(p_pivot: Node3D, p_spring: SpringArm3D, p_camera: Camera3D) -> void:
	camera_pivot = p_pivot
	camera_spring = p_spring
	camera = p_camera


func reset_orbit() -> void:
	orbit_yaw = 0.0
	_orbit_idle_timer = 0.0


func add_orbit_yaw(delta_rad: float) -> void:
	orbit_yaw = wrapf(orbit_yaw + delta_rad, -PI, PI)
	_orbit_idle_timer = 0.0


func set_orbit_yaw(yaw_rad: float) -> void:
	orbit_yaw = wrapf(yaw_rad, -PI, PI)
	_orbit_idle_timer = 0.0


func add_pitch(delta_rad: float) -> void:
	pitch = clampf(pitch + delta_rad, deg_to_rad(-72.0), deg_to_rad(68.0))


func apply_fov() -> void:
	if camera != null:
		camera.fov = clampf(GameSettings.fov + _current_fov_boost, 58.0, 96.0)


func trigger_foot_landing(impact_vy: float) -> void:
	if not GameSettings.head_bob_enabled:
		return
	var impact: float = clampf((-impact_vy - 1.8) / 10.0, 0.12, 1.0)
	_foot_landing_dip_vel = minf(_foot_landing_dip_vel, -impact * 1.65)


func get_foot_landing_dip() -> float:
	return _foot_landing_dip


func configure_target(
	state: int,
	is_third_person: bool,
	instant: bool,
	bike_pitch: float = 0.0,
	relax_kind: StringName = &""
) -> void:
	if camera_pivot == null or camera_spring == null or camera == null:
		return

	var eye_y: float = EYE_HEIGHT_FOOT
	if state == PlayerController.PlayerState.RIDING_BIKE:
		eye_y = EYE_HEIGHT_BIKE
	elif state == PlayerController.PlayerState.DRIVING_VEHICLE:
		eye_y = EYE_HEIGHT_CAR if is_third_person else 1.22
	elif state == PlayerController.PlayerState.SITTING_RELAX:
		if is_third_person:
			eye_y = 0.85
		else:
			eye_y = EYE_HEIGHT_RELAX_HAMMOCK if relax_kind == &"hammock" else EYE_HEIGHT_RELAX_BENCH

	var target_len: float = 0.0
	if is_third_person:
		if state == PlayerController.PlayerState.DRIVING_VEHICLE:
			target_len = SPRING_LEN_CAR
		elif state == PlayerController.PlayerState.RIDING_BIKE:
			target_len = SPRING_LEN_BIKE
		elif state == PlayerController.PlayerState.SITTING_RELAX:
			target_len = SPRING_LEN_RELAX
		elif state == PlayerController.PlayerState.FISHING:
			target_len = 3.4
		else:
			target_len = SPRING_LEN_FOOT

	_target_eye_y = eye_y
	_target_spring_len = target_len
	_target_pitch_offset = deg_to_rad(-10.0) if is_third_person else 0.0

	if instant:
		_current_eye_y = _target_eye_y
		_current_spring_len = _target_spring_len
		_current_pitch_offset = _target_pitch_offset
		_smoothed_cam_z = _target_spring_len
		_current_fov_boost = 0.0
		_bike_landing_dip = 0.0
		_bike_landing_pitch = 0.0
		_foot_landing_dip = 0.0
		_foot_landing_dip_vel = 0.0
		apply_fov()
		camera_pivot.position = Vector3(0.0, _current_eye_y, 0.0)
		camera_spring.spring_length = _current_spring_len
		camera.position.z = _smoothed_cam_z
		camera.cull_mask = (
			ALL_RENDER_LAYERS
			if is_third_person
			else (ALL_RENDER_LAYERS & (~PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN))
		)
		apply_angles(state, is_third_person, bike_pitch)
		camera.reset_physics_interpolation()


func step(
	delta: float,
	state: int,
	is_third_person: bool,
	step_smooth_y: float,
	veh_moving: bool,
	menu_open: bool,
	on_floor: bool,
	horiz_speed: float,
	gait_phase: float,
	bike_pitch: float,
	sway_roll: float = 0.0,
	bike_speed: float = 0.0,
	bike_landing_squat: float = 0.0,
	bike_ground_offset: float = 0.0,
	is_sprinting: bool = false
) -> void:
	var cam_t: float = 1.0 - exp(-11.0 * delta)
	_current_spring_len = lerpf(_current_spring_len, _target_spring_len, cam_t)
	_current_eye_y = lerpf(_current_eye_y, _target_eye_y, cam_t)
	_current_pitch_offset = lerpf(_current_pitch_offset, _target_pitch_offset, cam_t)

	if camera_spring != null:
		camera_spring.spring_length = _current_spring_len

	if camera != null:
		if _current_spring_len <= 0.35:
			camera.cull_mask = ALL_RENDER_LAYERS & (~PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN)
		else:
			camera.cull_mask = ALL_RENDER_LAYERS

	if state == PlayerController.PlayerState.RIDING_BIKE or state == PlayerController.PlayerState.DRIVING_VEHICLE:
		_orbit_idle_timer += delta
		if _orbit_idle_timer > 1.1 and veh_moving and not menu_open:
			orbit_yaw = lerpf(orbit_yaw, 0.0, 1.0 - exp(-2.8 * delta))
	elif state == PlayerController.PlayerState.SITTING_RELAX or state == PlayerController.PlayerState.FISHING:
		if not is_third_person:
			orbit_yaw = clampf(orbit_yaw, deg_to_rad(-115.0), deg_to_rad(115.0))
	elif state != PlayerController.PlayerState.ON_FOOT or not is_third_person:
		orbit_yaw = 0.0

	var target_bob := Vector3.ZERO
	if (
		state == PlayerController.PlayerState.ON_FOOT
		and not is_third_person
		and GameSettings.head_bob_enabled
		and on_floor
		and not menu_open
		and horiz_speed > 0.35
	):
		var bob_w: float = clampf(horiz_speed / PlayerController.WALK_SPEED, 0.0, 1.25)
		target_bob = Vector3(
			cos(gait_phase) * 0.009 * bob_w,
			sin(gait_phase * 2.0) * 0.020 * bob_w,
			0.0
		)
	_head_bob_offset = _head_bob_offset.lerp(target_bob, 1.0 - exp(-12.0 * delta))

	# FOV dinâmico sutil na bike (+3° a +5°) e na corrida a pé (+2.0° a +2.4°), somado ao GameSettings.fov
	var target_fov_boost: float = 0.0
	var bike_y_off: float = 0.0
	var target_land_dip: float = 0.0
	var target_land_pitch: float = 0.0
	if state == PlayerController.PlayerState.RIDING_BIKE:
		var spd_t: float = clampf((absf(bike_speed) - 3.2) / 6.5, 0.0, 1.0)
		var descent_t: float = clampf(-bike_pitch / deg_to_rad(18.0), 0.0, 1.0) * spd_t
		target_fov_boost = spd_t * 3.2 + descent_t * 1.8
		bike_y_off = bike_ground_offset * (0.45 if is_third_person else 0.85)
		if GameSettings.head_bob_enabled and not menu_open:
			target_land_dip = -bike_landing_squat * (0.40 if is_third_person else 0.58)
			target_land_pitch = -bike_landing_squat * (0.20 if is_third_person else 0.34)
	elif state == PlayerController.PlayerState.ON_FOOT and not menu_open and is_sprinting and horiz_speed > 3.8:
		var sprint_t: float = clampf((horiz_speed - 3.8) / maxf(PlayerController.SPRINT_SPEED - 3.8, 0.5), 0.0, 1.0)
		target_fov_boost = sprint_t * 2.4

	if GameSettings.head_bob_enabled and not menu_open and (
		state == PlayerController.PlayerState.ON_FOOT or state == PlayerController.PlayerState.CAMERA_MODE
	):
		var spring_dt: float = minf(delta, 0.04)
		_foot_landing_dip_vel += (-_foot_landing_dip * 140.0 - _foot_landing_dip_vel * 20.0) * spring_dt
		_foot_landing_dip = clampf(_foot_landing_dip + _foot_landing_dip_vel * spring_dt, -0.14, 0.025)
	else:
		_foot_landing_dip = 0.0
		_foot_landing_dip_vel = 0.0

	_current_fov_boost = lerpf(_current_fov_boost, target_fov_boost, 1.0 - exp(-5.2 * delta))
	_bike_landing_dip = lerpf(_bike_landing_dip, target_land_dip, 1.0 - exp(-18.0 * delta))
	_bike_landing_pitch = lerpf(_bike_landing_pitch, target_land_pitch, 1.0 - exp(-18.0 * delta))
	apply_fov()

	if camera_pivot != null:
		var bike_fp_z: float = -0.06 if (state == PlayerController.PlayerState.RIDING_BIKE and not is_third_person) else 0.0
		var foot_dip_y: float = _foot_landing_dip * (0.70 if is_third_person else 1.0)
		camera_pivot.position = Vector3(
			_head_bob_offset.x,
			_current_eye_y + step_smooth_y + _head_bob_offset.y + bike_y_off + _bike_landing_dip + foot_dip_y,
			bike_fp_z
		)
		apply_angles(state, is_third_person, bike_pitch, sway_roll)

	if camera_spring != null and camera != null:
		var probe_z: float = camera_spring.get_hit_length()
		if probe_z < _smoothed_cam_z:
			_smoothed_cam_z = lerpf(_smoothed_cam_z, probe_z, 1.0 - exp(-26.0 * delta))
			_smoothed_cam_z = minf(_smoothed_cam_z, probe_z)
		else:
			_smoothed_cam_z = lerpf(_smoothed_cam_z, probe_z, 1.0 - exp(-5.5 * delta))
		camera.position.z = _smoothed_cam_z


func apply_angles(state: int, is_third_person: bool, bike_pitch: float = 0.0, sway_roll: float = 0.0) -> void:
	if camera_pivot == null:
		return
	var extra_pitch: float = 0.0
	if state == PlayerController.PlayerState.RIDING_BIKE:
		extra_pitch = bike_pitch * (0.28 if is_third_person else 0.48) + _bike_landing_pitch
	elif state == PlayerController.PlayerState.ON_FOOT and not is_third_person:
		extra_pitch = _foot_landing_dip * 0.18
	var clamped_x: float = clampf(
		pitch + _current_pitch_offset + extra_pitch, deg_to_rad(-72.0), deg_to_rad(55.0)
	)
	var roll_z: float = sway_roll * 0.35 if (state == PlayerController.PlayerState.SITTING_RELAX and not is_third_person) else 0.0
	camera_pivot.rotation = Vector3(clamped_x, orbit_yaw, roll_z)
