class_name PlayerController
extends CharacterBody3D
## Controlador do jogador com máquina de estados explícita, avatar articulado modular,
## step-up suave, câmera híbrida fluida (PlayerCameraRig), passos por superfície e foco de UI.

enum PlayerState {
	ON_FOOT = 0,
	RIDING_BIKE = 1,
	DRIVING_VEHICLE = 2,
	CAMP_SHELTER = 3,
	CAMERA_MODE = 4,
	UI_MENU = 5,
}

signal state_changed(new_state: PlayerState)
signal view_mode_changed(third_person: bool)

const WALK_SPEED: float = 4.6
const SPRINT_SPEED: float = 7.0
const JUMP_VELOCITY: float = 5.4
const GRAVITY: float = 20.0
const MAX_STEP_HEIGHT: float = 0.26
const EYE_HEIGHT_FOOT: float = PlayerCameraRig.EYE_HEIGHT_FOOT

const STATE_LABELS: Dictionary[int, String] = {
	PlayerState.ON_FOOT: "A pé",
	PlayerState.RIDING_BIKE: "Bicicleta",
	PlayerState.DRIVING_VEHICLE: "Dirigindo",
	PlayerState.CAMP_SHELTER: "Abrigo",
	PlayerState.CAMERA_MODE: "Câmera",
	PlayerState.UI_MENU: "Menu",
}

var current_state: PlayerState = PlayerState.ON_FOOT
var is_third_person: bool = false
var foot_prefers_third_person: bool = false
var vehicle_prefers_third_person: bool = true

var needs: NeedsSimulator = NeedsSimulator.new()
var inventory: Inventory = Inventory.new()
var interaction: InteractionComponent = null
var avatar_rig: PlayerAvatarRig = null
var camera_rig: PlayerCameraRig = PlayerCameraRig.new()
var surface_mask: SurfaceMask = null
var active_bike: Node3D = null
var active_vehicle: Node3D = null
var is_sheltered: bool = false
var is_raining: bool = false
var near_campfire: bool = false

var _yaw: float = 0.0
var _facing_yaw: float = 0.0
var _turn_rate: float = 0.0
var _step_smooth_y: float = 0.0
var _was_on_floor_foot: bool = true
var _prev_vy_foot: float = 0.0
var _open_ui_menus: Array[StringName] = []
var _footstep_player: AudioStreamPlayer3D = null
var _land_player: AudioStreamPlayer3D = null

var _default_layer: int = PhysicsLayers.ACTORS
var _default_mask: int = (
	PhysicsLayers.WORLD_SOLID
	| PhysicsLayers.TERRAIN
	| PhysicsLayers.VEHICLES
	| PhysicsLayers.PROPS_LOW
)

# Controles simulados para testes determinísticos (sem depender de eventos de teclado do SO)
var _sim_active: bool = false
var _sim_move: Vector2 = Vector2.ZERO
var _sim_sprint: bool = false
var _sim_brake: bool = false
var _sim_hop: bool = false

@onready var visual_root: Node3D = %VisualRoot
@onready var backpack_slot: Node3D = %BackpackSlot
@onready var camera_pivot: Node3D = %CameraPivot
@onready var camera_spring: SpringArm3D = %CameraSpring
@onready var camera: Camera3D = %Camera3D


func _ready() -> void:
	InputActions.ensure_registered()
	inventory.setup_starter_pack()
	collision_layer = _default_layer
	collision_mask = _default_mask
	_ensure_avatar_visuals()
	_setup_audio()

	interaction = InteractionComponent.new()
	interaction.name = "InteractionComponent"
	add_child(interaction)

	camera_spring.collision_mask = PhysicsLayers.CAMERA_COLLISION
	camera_spring.add_excluded_object(get_rid())
	camera_rig.setup(camera_pivot, camera_spring, camera)
	_yaw = wrapf(rotation.y, -PI, PI)
	_facing_yaw = _yaw
	GameSettings.settings_changed.connect(camera_rig.apply_fov)
	camera_rig.apply_fov()
	camera_rig.configure_target(current_state, is_third_person, true, _current_bike_pitch())


func setup(p_surface_mask: SurfaceMask) -> void:
	surface_mask = p_surface_mask


func activate_camera() -> void:
	if camera != null:
		camera.current = true


func get_aim_yaw() -> float:
	return _yaw


func get_aim_forward() -> Vector3:
	return -Basis(Vector3.UP, _yaw).z


func set_camera_orbit_yaw(yaw_rad: float) -> void:
	camera_rig.orbit_yaw = wrapf(yaw_rad, -PI, PI)
	if current_state == PlayerState.ON_FOOT and is_third_person:
		_yaw = wrapf(_facing_yaw + camera_rig.orbit_yaw, -PI, PI)
	camera_rig.apply_angles(current_state, is_third_person, _current_bike_pitch())


func set_simulated_input(
	active: bool,
	move_vec: Vector2 = Vector2.ZERO,
	sprint: bool = false,
	brake: bool = false,
	hop: bool = false
) -> void:
	_sim_active = active
	_sim_move = move_vec
	_sim_sprint = sprint
	_sim_brake = brake
	_sim_hop = hop


func set_ui_menu_open(menu_id: StringName, open: bool) -> void:
	if open:
		if not _open_ui_menus.has(menu_id):
			_open_ui_menus.append(menu_id)
		if current_state == PlayerState.ON_FOOT:
			velocity.x = 0.0
			velocity.z = 0.0
		if DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		_open_ui_menus.erase(menu_id)
		if _open_ui_menus.is_empty() and not _sim_active and DisplayServer.get_name() != "headless":
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func has_open_ui_menu() -> bool:
	return not _open_ui_menus.is_empty()


func is_ui_menu_open(menu_id: StringName) -> bool:
	return _open_ui_menus.has(menu_id)


func teleport_to(world_pos: Vector3, yaw_rad: float = 0.0) -> void:
	global_position = world_pos
	_yaw = wrapf(yaw_rad, -PI, PI)
	_facing_yaw = _yaw
	_turn_rate = 0.0
	rotation.y = _facing_yaw
	camera_rig.reset_orbit()
	_step_smooth_y = 0.0
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	if camera_pivot != null:
		camera_pivot.reset_physics_interpolation()
	if camera != null:
		camera.reset_physics_interpolation()


func toggle_view_mode() -> void:
	if current_state == PlayerState.CAMP_SHELTER or current_state == PlayerState.CAMERA_MODE:
		return
	var next_tp: bool = not is_third_person
	if current_state == PlayerState.ON_FOOT:
		foot_prefers_third_person = next_tp
	elif current_state == PlayerState.RIDING_BIKE or current_state == PlayerState.DRIVING_VEHICLE:
		vehicle_prefers_third_person = next_tp
	set_view_mode(next_tp, false)


func set_view_mode(third_person: bool, instant: bool = true) -> void:
	is_third_person = third_person
	if current_state == PlayerState.ON_FOOT:
		if not is_third_person:
			_facing_yaw = _yaw
			_turn_rate = 0.0
			rotation.y = _facing_yaw
			camera_rig.orbit_yaw = 0.0
			reset_physics_interpolation()
			if camera_pivot != null:
				camera_pivot.reset_physics_interpolation()
		else:
			camera_rig.orbit_yaw = wrapf(_yaw - _facing_yaw, -PI, PI)
	camera_rig.configure_target(current_state, is_third_person, instant, _current_bike_pitch())
	view_mode_changed.emit(is_third_person)


func enter_state(next: PlayerState) -> void:
	if current_state == next:
		return
	_exit_state(current_state)
	current_state = next
	_enter_state_setup(next)
	state_changed.emit(current_state)


func mount_bike(bike: Node3D) -> void:
	if bike == null or current_state != PlayerState.ON_FOOT:
		return
	active_bike = bike
	_begin_mount(bike, &"set_rider", PlayerState.RIDING_BIKE)


func dismount_bike() -> void:
	if current_state != PlayerState.RIDING_BIKE or active_bike == null:
		return
	var bike: Node3D = active_bike
	active_bike = null
	_finish_dismount(bike, &"set_rider")


func mount_vehicle(vehicle: Node3D) -> void:
	if vehicle == null or current_state != PlayerState.ON_FOOT:
		return
	active_vehicle = vehicle
	_begin_mount(vehicle, &"set_driver", PlayerState.DRIVING_VEHICLE)


func dismount_vehicle() -> void:
	if current_state != PlayerState.DRIVING_VEHICLE or active_vehicle == null:
		return
	var veh: Node3D = active_vehicle
	active_vehicle = null
	_finish_dismount(veh, &"set_driver")


func _begin_mount(veh: Node3D, bind_method: StringName, next_state: PlayerState) -> void:
	if veh.has_method(bind_method):
		veh.call(bind_method, self)
	if veh is CollisionObject3D:
		camera_spring.add_excluded_object((veh as CollisionObject3D).get_rid())
	camera_rig.reset_orbit()
	enter_state(next_state)


func _finish_dismount(veh: Node3D, bind_method: StringName) -> void:
	var exit_pos: Vector3 = StepClimbHelper.find_safe_exit_position(get_world_3d(), veh)
	var exit_yaw: float = veh.global_rotation.y
	if veh.has_method(bind_method):
		veh.call(bind_method, null)
	if veh is CollisionObject3D:
		camera_spring.remove_excluded_object((veh as CollisionObject3D).get_rid())
	enter_state(PlayerState.ON_FOOT)
	teleport_to(exit_pos, exit_yaw)


func get_state_label() -> String:
	return STATE_LABELS.get(current_state, "A pé")


func _unhandled_input(event: InputEvent) -> void:
	if _sim_active or has_open_ui_menu() or current_state == PlayerState.UI_MENU:
		return

	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var motion: InputEventMouseMotion = event as InputEventMouseMotion
		var sens: float = GameSettings.mouse_sensitivity
		camera_rig.add_pitch(-motion.relative.y * sens)
		if current_state == PlayerState.RIDING_BIKE or current_state == PlayerState.DRIVING_VEHICLE:
			camera_rig.add_orbit_yaw(-motion.relative.x * sens)
		elif current_state == PlayerState.ON_FOOT and is_third_person:
			# Em 3ª pessoa a pé, o mouse orbita livremente sem travar o corpo do personagem
			_yaw = wrapf(_yaw - motion.relative.x * sens, -PI, PI)
			camera_rig.orbit_yaw = wrapf(_yaw - _facing_yaw, -PI, PI)
		else:
			_yaw = wrapf(_yaw - motion.relative.x * sens, -PI, PI)
			_facing_yaw = _yaw
			camera_rig.orbit_yaw = 0.0
			if current_state == PlayerState.ON_FOOT or current_state == PlayerState.CAMERA_MODE or current_state == PlayerState.CAMP_SHELTER:
				rotation.y = _yaw
		camera_rig.apply_angles(current_state, is_third_person, _current_bike_pitch())
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			if DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT and current_state == PlayerState.RIDING_BIKE:
			if active_bike is BicycleController:
				(active_bike as BicycleController).ring_bell()
	elif event.is_action_pressed(&"toggle_camera"):
		toggle_view_mode()
	elif event.is_action_pressed(&"interact"):
		_handle_interact_input()
	elif event.is_action_pressed(&"bike_bell") and current_state == PlayerState.RIDING_BIKE:
		if active_bike is BicycleController:
			(active_bike as BicycleController).ring_bell()
	elif event.is_action_pressed(&"toggle_headlight") and current_state == PlayerState.RIDING_BIKE:
		if active_bike is BicycleController:
			(active_bike as BicycleController).toggle_headlight()


func _physics_process(delta: float) -> void:
	match current_state:
		PlayerState.ON_FOOT:
			_physics_on_foot(delta)
		PlayerState.RIDING_BIKE:
			_physics_riding_bike(delta)
		PlayerState.DRIVING_VEHICLE:
			_physics_driving_vehicle(delta)
		PlayerState.CAMP_SHELTER:
			_step_needs(delta, &"resting")
		PlayerState.CAMERA_MODE:
			_physics_on_foot(delta * 0.55)
		PlayerState.UI_MENU:
			_step_needs(delta, &"idle")

	_step_smooth_y = lerpf(_step_smooth_y, 0.0, 1.0 - exp(-15.0 * delta))
	if visual_root != null and current_state != PlayerState.RIDING_BIKE:
		visual_root.position = Vector3(0.0, _step_smooth_y, 0.0)

	var veh_moving: bool = false
	if current_state == PlayerState.RIDING_BIKE and active_bike is BicycleController:
		veh_moving = absf((active_bike as BicycleController).forward_speed) > 1.0
	elif current_state == PlayerState.DRIVING_VEHICLE and active_vehicle is VehicleController:
		veh_moving = (active_vehicle as VehicleController).linear_velocity.length() > 1.5

	camera_rig.step(
		delta, current_state, is_third_person, _step_smooth_y, veh_moving, has_open_ui_menu(),
		is_on_floor(), Vector2(velocity.x, velocity.z).length(),
		avatar_rig.gait_phase if avatar_rig != null else 0.0, _current_bike_pitch()
	)


func _physics_on_foot(delta: float) -> void:
	var menu_locked: bool = has_open_ui_menu()
	var move_in: Vector2 = Vector2.ZERO if menu_locked else _read_move_input()
	var sprinting: bool = false if menu_locked else (_sim_sprint if _sim_active else Input.is_action_pressed(&"sprint"))
	var speed: float = (SPRINT_SPEED if sprinting else WALK_SPEED) * needs.movement_speed_multiplier()

	var cam_basis := Basis(Vector3.UP, _yaw)
	var forward: Vector3 = -cam_basis.z
	var right: Vector3 = cam_basis.x
	var wish_dir: Vector3 = (right * move_in.x + forward * move_in.y)
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 1.0:
		wish_dir = wish_dir.normalized()

	# Em 3ª pessoa a pé o personagem gira suavemente para a direção do deslocamento;
	# em 1ª pessoa (ou modo câmera) acompanha diretamente o yaw da visão.
	if current_state == PlayerState.ON_FOOT and is_third_person:
		if wish_dir.length_squared() > 0.01:
			var target_facing: float = atan2(-wish_dir.x, -wish_dir.z)
			var prev_facing: float = _facing_yaw
			_facing_yaw = wrapf(lerp_angle(_facing_yaw, target_facing, 1.0 - exp(-12.5 * delta)), -PI, PI)
			var raw_rate: float = angle_difference(prev_facing, _facing_yaw) / maxf(delta, 0.001)
			_turn_rate = lerpf(_turn_rate, clampf(raw_rate, -6.0, 6.0), 1.0 - exp(-14.0 * delta))
		else:
			_turn_rate = lerpf(_turn_rate, 0.0, 1.0 - exp(-12.0 * delta))
		rotation.y = _facing_yaw
		camera_rig.orbit_yaw = wrapf(_yaw - _facing_yaw, -PI, PI)
	else:
		_facing_yaw = _yaw
		_turn_rate = 0.0
		rotation.y = _facing_yaw
		camera_rig.orbit_yaw = 0.0

	velocity.x = lerpf(velocity.x, wish_dir.x * speed, clampf(delta * 12.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, wish_dir.z * speed, clampf(delta * 12.0, 0.0, 1.0))

	var was_floor: bool = is_on_floor()
	var jumped: bool = false
	if not was_floor:
		velocity.y -= GRAVITY * delta
	elif current_state != PlayerState.CAMERA_MODE and not _sim_active and not menu_locked and Input.is_action_just_pressed(&"jump"):
		velocity.y = JUMP_VELOCITY
		jumped = true

	var wish_vel_xz := Vector3(velocity.x, 0.0, velocity.z)
	move_and_slide()

	if was_floor and not jumped and wish_dir.length_squared() > 0.04:
		var climbed: float = StepClimbHelper.try_step_up(self, wish_vel_xz, delta, MAX_STEP_HEIGHT, 0.18)
		if climbed > 0.0:
			_step_smooth_y = clampf(_step_smooth_y - climbed, -0.30, 0.0)

	if is_on_floor() and not _was_on_floor_foot and _prev_vy_foot < -2.4:
		if _land_player != null:
			_land_player.volume_db = lerpf(-18.0, -9.0, clampf(-_prev_vy_foot / 10.0, 0.0, 1.0))
			_land_player.play()
	_was_on_floor_foot = is_on_floor()
	_prev_vy_foot = velocity.y

	if avatar_rig != null:
		avatar_rig.update_on_foot(
			delta, Vector2(velocity.x, velocity.z).length(), velocity.y,
			is_on_floor(), sprinting, camera_rig.pitch, _turn_rate, is_third_person
		)

	if interaction != null and camera != null and not menu_locked:
		interaction.update_target(self, camera_pivot.global_position, -camera.global_transform.basis.z)

	_step_needs(delta, &"walking" if wish_dir.length_squared() > 0.04 else &"idle")


func _physics_riding_bike(delta: float) -> void:
	if active_bike == null or not is_instance_valid(active_bike):
		enter_state(PlayerState.ON_FOOT)
		return
	var menu_locked: bool = has_open_ui_menu()
	var move_in: Vector2 = Vector2.ZERO if menu_locked else _read_move_input()
	var braking: bool = _sim_brake if _sim_active else false
	var hop_pressed: bool = false if menu_locked else (_sim_hop if _sim_active else Input.is_action_just_pressed(&"jump"))

	if active_bike is BicycleController:
		var bike: BicycleController = active_bike as BicycleController
		bike.drive_step(
			move_in.y, -move_in.x, braking, delta, surface_mask, needs.movement_speed_multiplier(), hop_pressed
		)
		global_position = bike.global_position
		global_rotation = Vector3(0.0, bike.global_rotation.y, 0.0)
		if avatar_rig != null:
			var pedal_eff: float = clampf(move_in.y, 0.0, 1.0) if bike.forward_speed > 0.3 else 0.0
			avatar_rig.update_riding_bike(
				delta, bike.get_bike_pivot_world_transform(), bike.get_rider_seat_world(),
				bike.get_left_grip_world(), bike.get_right_grip_world(),
				bike.get_left_pedal_world(), bike.get_right_pedal_world(),
				camera_rig.orbit_yaw, camera_rig.pitch, pedal_eff
			)
	elif active_bike.has_method(&"drive_step"):
		active_bike.call(&"drive_step", move_in.y, -move_in.x, braking, delta, surface_mask, needs.movement_speed_multiplier())
		global_position = active_bike.global_position
		global_rotation = Vector3(0.0, active_bike.global_rotation.y, 0.0)

	_yaw = global_rotation.y
	_facing_yaw = _yaw
	_step_needs(delta, &"cycling" if absf(move_in.y) > 0.1 else &"idle")


func _physics_driving_vehicle(delta: float) -> void:
	if active_vehicle == null or not is_instance_valid(active_vehicle):
		enter_state(PlayerState.ON_FOOT)
		return
	var menu_locked: bool = has_open_ui_menu()
	var move_in: Vector2 = Vector2.ZERO if menu_locked else _read_move_input()
	var braking: bool = true if menu_locked else (_sim_brake if _sim_active else Input.is_action_pressed(&"brake"))
	if active_vehicle.has_method(&"drive_step"):
		active_vehicle.call(&"drive_step", move_in.y, -move_in.x, braking, delta, surface_mask)
	var seat: Node3D = active_vehicle.get_node_or_null("SeatAnchor") as Node3D
	if seat != null:
		global_position = seat.global_position
		global_rotation = Vector3(0.0, active_vehicle.global_rotation.y, 0.0)
	_yaw = global_rotation.y
	_facing_yaw = _yaw
	_step_needs(delta, &"driving")


func _step_needs(delta: float, activity: StringName) -> void:
	var day_sec: float = maxf(GameSettings.day_duration_seconds, 60.0)
	needs.step((delta / day_sec) * 24.0, activity, is_sheltered, is_raining, near_campfire)


func _handle_interact_input() -> void:
	if current_state == PlayerState.RIDING_BIKE:
		dismount_bike()
		return
	if current_state == PlayerState.DRIVING_VEHICLE:
		dismount_vehicle()
		return
	if current_state == PlayerState.ON_FOOT and interaction != null:
		interaction.trigger_interaction(self)


func _read_move_input() -> Vector2:
	if _sim_active:
		return _sim_move
	return Vector2(Input.get_axis(&"move_left", &"move_right"), Input.get_axis(&"move_back", &"move_forward"))


func _current_bike_pitch() -> float:
	if active_bike is BicycleController:
		return (active_bike as BicycleController).get_visual_pitch()
	return 0.0


func _exit_state(prev: PlayerState) -> void:
	if prev == PlayerState.RIDING_BIKE or prev == PlayerState.DRIVING_VEHICLE:
		collision_layer = _default_layer
		collision_mask = _default_mask
		camera_rig.reset_orbit()
		if visual_root != null:
			visual_root.visible = true
			visual_root.position = Vector3.ZERO
		if avatar_rig != null:
			avatar_rig.reset_neutral_pose()
	elif prev == PlayerState.CAMP_SHELTER:
		is_sheltered = false
		GameSettings.set_ambience_sheltered(false)


func _enter_state_setup(next: PlayerState) -> void:
	match next:
		PlayerState.ON_FOOT:
			collision_layer = _default_layer
			collision_mask = _default_mask
			is_third_person = foot_prefers_third_person
			if visual_root != null:
				visual_root.visible = true
			if avatar_rig != null:
				avatar_rig.reset_neutral_pose()
		PlayerState.RIDING_BIKE:
			collision_layer = 0
			collision_mask = 0
			velocity = Vector3.ZERO
			is_third_person = vehicle_prefers_third_person
			if visual_root != null:
				visual_root.visible = true
				visual_root.position = Vector3.ZERO
		PlayerState.DRIVING_VEHICLE:
			collision_layer = 0
			collision_mask = 0
			velocity = Vector3.ZERO
			is_third_person = vehicle_prefers_third_person
			if visual_root != null:
				visual_root.visible = false
		PlayerState.CAMP_SHELTER:
			collision_layer = 0
			collision_mask = 0
			velocity = Vector3.ZERO
			is_sheltered = true
			is_third_person = false
			GameSettings.set_ambience_sheltered(true)
		PlayerState.CAMERA_MODE:
			is_third_person = false
		PlayerState.UI_MENU:
			velocity = Vector3.ZERO
	camera_rig.configure_target(current_state, is_third_person, true, _current_bike_pitch())
	reset_physics_interpolation()


func _on_footstep_triggered(_is_left: bool, speed_ratio: float) -> void:
	if _footstep_player == null or current_state != PlayerState.ON_FOOT:
		return
	var surf_key: StringName = ProceduralAudioBank.resolve_surface_sound_key(
		get_world_3d(), global_position, surface_mask
	)
	_footstep_player.stream = ProceduralAudioBank.get_footstep_randomizer(surf_key)
	_footstep_player.volume_db = lerpf(-18.0, -9.5, speed_ratio)
	_footstep_player.play()


func _setup_audio() -> void:
	_footstep_player = _make_sfx_player("FootstepAudio", null)
	_land_player = _make_sfx_player("LandAudio", ProceduralAudioBank.get_hop_land_stream())


func _make_sfx_player(node_name: String, stream: AudioStream) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.bus = &"SFX"
	p.stream = stream
	p.unit_size = 5.0
	p.max_distance = 18.0
	add_child(p)
	return p


func _ensure_avatar_visuals() -> void:
	if visual_root == null or avatar_rig != null:
		return
	avatar_rig = PlayerAvatarRig.new()
	avatar_rig.name = "AvatarRig"
	visual_root.add_child(avatar_rig)
	avatar_rig.setup(backpack_slot)
	avatar_rig.footstep_triggered.connect(_on_footstep_triggered)
