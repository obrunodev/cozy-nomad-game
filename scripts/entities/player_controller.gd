class_name PlayerController
extends CharacterBody3D
## Controlador do jogador com máquina de estados explícita, avatar modular e câmera híbrida 1ª/3ª pessoa.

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
const EYE_HEIGHT_FOOT: float = 1.56
const EYE_HEIGHT_BIKE: float = 1.48
const EYE_HEIGHT_CAR: float = 1.85
const SPRING_LEN_FOOT: float = 3.6
const SPRING_LEN_BIKE: float = 4.4
const SPRING_LEN_CAR: float = 5.8
const ALL_RENDER_LAYERS: int = 1048575

var current_state: PlayerState = PlayerState.ON_FOOT
var is_third_person: bool = false
var foot_prefers_third_person: bool = false
var vehicle_prefers_third_person: bool = true

var needs: NeedsSimulator = NeedsSimulator.new()
var inventory: Inventory = Inventory.new()
var interaction: InteractionComponent = null
var surface_mask: SurfaceMask = null
var active_bike: Node3D = null
var active_vehicle: Node3D = null
var is_sheltered: bool = false
var is_raining: bool = false
var near_campfire: bool = false

var _yaw: float = 0.0
var _pitch: float = -0.06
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

	interaction = InteractionComponent.new()
	interaction.name = "InteractionComponent"
	add_child(interaction)

	camera_spring.collision_mask = PhysicsLayers.CAMERA_COLLISION
	camera_spring.add_excluded_object(get_rid())
	_yaw = rotation.y
	_apply_camera_rig()


func setup(p_surface_mask: SurfaceMask) -> void:
	surface_mask = p_surface_mask


func activate_camera() -> void:
	if camera != null:
		camera.current = true


func set_simulated_input(active: bool, move_vec: Vector2 = Vector2.ZERO, sprint: bool = false, brake: bool = false) -> void:
	_sim_active = active
	_sim_move = move_vec
	_sim_sprint = sprint
	_sim_brake = brake


func teleport_to(world_pos: Vector3, yaw_rad: float = 0.0) -> void:
	global_position = world_pos
	_yaw = yaw_rad
	rotation.y = _yaw
	velocity = Vector3.ZERO
	reset_physics_interpolation()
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
	set_view_mode(next_tp)


func set_view_mode(third_person: bool) -> void:
	is_third_person = third_person
	_apply_camera_rig()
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
	if bike.has_method(&"set_rider"):
		bike.call(&"set_rider", self)
	if bike is CollisionObject3D:
		camera_spring.add_excluded_object((bike as CollisionObject3D).get_rid())
	enter_state(PlayerState.RIDING_BIKE)


func dismount_bike() -> void:
	if current_state != PlayerState.RIDING_BIKE or active_bike == null:
		return
	var bike: Node3D = active_bike
	var exit_pos: Vector3 = _find_safe_exit_position(bike)
	var exit_yaw: float = bike.global_rotation.y
	if bike.has_method(&"set_rider"):
		bike.call(&"set_rider", null)
	if bike is CollisionObject3D:
		camera_spring.remove_excluded_object((bike as CollisionObject3D).get_rid())
	active_bike = null
	enter_state(PlayerState.ON_FOOT)
	teleport_to(exit_pos, exit_yaw)


func mount_vehicle(vehicle: Node3D) -> void:
	if vehicle == null or current_state != PlayerState.ON_FOOT:
		return
	active_vehicle = vehicle
	if vehicle.has_method(&"set_driver"):
		vehicle.call(&"set_driver", self)
	if vehicle is CollisionObject3D:
		camera_spring.add_excluded_object((vehicle as CollisionObject3D).get_rid())
	enter_state(PlayerState.DRIVING_VEHICLE)


func dismount_vehicle() -> void:
	if current_state != PlayerState.DRIVING_VEHICLE or active_vehicle == null:
		return
	var veh: Node3D = active_vehicle
	var exit_pos: Vector3 = _find_safe_exit_position(veh)
	var exit_yaw: float = veh.global_rotation.y
	if veh.has_method(&"set_driver"):
		veh.call(&"set_driver", null)
	if veh is CollisionObject3D:
		camera_spring.remove_excluded_object((veh as CollisionObject3D).get_rid())
	active_vehicle = null
	enter_state(PlayerState.ON_FOOT)
	teleport_to(exit_pos, exit_yaw)


func get_state_label() -> String:
	match current_state:
		PlayerState.ON_FOOT:
			return "A pé"
		PlayerState.RIDING_BIKE:
			return "Bicicleta"
		PlayerState.DRIVING_VEHICLE:
			return "Dirigindo"
		PlayerState.CAMP_SHELTER:
			return "Abrigo"
		PlayerState.CAMERA_MODE:
			return "Câmera"
		PlayerState.UI_MENU:
			return "Menu"
		_:
			return "A pé"


func _unhandled_input(event: InputEvent) -> void:
	if _sim_active:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if current_state != PlayerState.UI_MENU:
			var motion: InputEventMouseMotion = event as InputEventMouseMotion
			var sens: float = GameSettings.mouse_sensitivity
			_yaw -= motion.relative.x * sens
			_pitch = clampf(_pitch - motion.relative.y * sens, deg_to_rad(-72.0), deg_to_rad(68.0))
			if current_state == PlayerState.ON_FOOT or current_state == PlayerState.CAMERA_MODE:
				rotation.y = _yaw
			_apply_camera_angles()
	elif event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and current_state != PlayerState.UI_MENU:
			if DisplayServer.get_name() != "headless":
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed(&"cancel"):
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event.is_action_pressed(&"toggle_camera"):
		toggle_view_mode()
	elif event.is_action_pressed(&"interact"):
		_handle_interact_input()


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


func _physics_on_foot(delta: float) -> void:
	var move_in: Vector2 = _read_move_input()
	var sprinting: bool = _sim_sprint if _sim_active else Input.is_action_pressed(&"sprint")
	var speed_base: float = SPRINT_SPEED if sprinting else WALK_SPEED
	var speed: float = speed_base * needs.movement_speed_multiplier()

	var forward: Vector3 = -global_transform.basis.z
	var right: Vector3 = global_transform.basis.x
	var wish_dir: Vector3 = (right * move_in.x + forward * move_in.y)
	wish_dir.y = 0.0
	if wish_dir.length_squared() > 1.0:
		wish_dir = wish_dir.normalized()

	velocity.x = lerpf(velocity.x, wish_dir.x * speed, clampf(delta * 12.0, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, wish_dir.z * speed, clampf(delta * 12.0, 0.0, 1.0))

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	elif not _sim_active and Input.is_action_just_pressed(&"jump"):
		velocity.y = JUMP_VELOCITY

	move_and_slide()

	if interaction != null and camera != null:
		interaction.update_target(self, camera_pivot.global_position, -camera.global_transform.basis.z)

	var activity: StringName = &"walking" if wish_dir.length_squared() > 0.04 else &"idle"
	_step_needs(delta, activity)


func _physics_riding_bike(delta: float) -> void:
	if active_bike == null or not is_instance_valid(active_bike):
		enter_state(PlayerState.ON_FOOT)
		return
	var move_in: Vector2 = _read_move_input()
	var braking: bool = _sim_brake if _sim_active else Input.is_action_pressed(&"brake")
	if active_bike.has_method(&"drive_step"):
		active_bike.call(
			&"drive_step", move_in.y, -move_in.x, braking, delta, surface_mask, needs.movement_speed_multiplier()
		)
	var seat: Node3D = active_bike.get_node_or_null("SeatAnchor") as Node3D
	if seat != null:
		global_position = seat.global_position
		global_rotation = Vector3(0.0, active_bike.global_rotation.y, 0.0)
	else:
		global_position = active_bike.global_position + Vector3(0.0, 0.35, 0.0)
		global_rotation = Vector3(0.0, active_bike.global_rotation.y, 0.0)

	_yaw = global_rotation.y
	_apply_camera_angles()
	_step_needs(delta, &"cycling" if absf(move_in.y) > 0.1 else &"idle")


func _physics_driving_vehicle(delta: float) -> void:
	if active_vehicle == null or not is_instance_valid(active_vehicle):
		enter_state(PlayerState.ON_FOOT)
		return
	var move_in: Vector2 = _read_move_input()
	var braking: bool = _sim_brake if _sim_active else Input.is_action_pressed(&"brake")
	if active_vehicle.has_method(&"drive_step"):
		active_vehicle.call(&"drive_step", move_in.y, -move_in.x, braking, delta, surface_mask)
	var seat: Node3D = active_vehicle.get_node_or_null("SeatAnchor") as Node3D
	if seat != null:
		global_position = seat.global_position
		global_rotation = Vector3(0.0, active_vehicle.global_rotation.y, 0.0)
	_yaw = global_rotation.y
	_apply_camera_angles()
	_step_needs(delta, &"driving")


func _step_needs(delta: float, activity: StringName) -> void:
	var day_sec: float = maxf(GameSettings.day_duration_seconds, 60.0)
	var delta_hours: float = (delta / day_sec) * 24.0
	needs.step(delta_hours, activity, is_sheltered, is_raining, near_campfire)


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
	var x: float = Input.get_axis(&"move_left", &"move_right")
	var y: float = Input.get_axis(&"move_back", &"move_forward")
	return Vector2(x, y)


func _exit_state(prev: PlayerState) -> void:
	if prev == PlayerState.RIDING_BIKE or prev == PlayerState.DRIVING_VEHICLE:
		collision_layer = _default_layer
		collision_mask = _default_mask
		if visual_root != null:
			visual_root.visible = true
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
		PlayerState.RIDING_BIKE:
			collision_layer = 0
			collision_mask = 0
			velocity = Vector3.ZERO
			is_third_person = vehicle_prefers_third_person
			if visual_root != null:
				visual_root.visible = true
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
	_apply_camera_rig()
	reset_physics_interpolation()


func _apply_camera_rig() -> void:
	if camera_pivot == null or camera_spring == null or camera == null:
		return

	var eye_y: float = EYE_HEIGHT_FOOT
	if current_state == PlayerState.RIDING_BIKE:
		eye_y = EYE_HEIGHT_BIKE
	elif current_state == PlayerState.DRIVING_VEHICLE:
		eye_y = EYE_HEIGHT_CAR if is_third_person else 1.22
	camera_pivot.position = Vector3(0.0, eye_y, 0.0)

	if is_third_person:
		if current_state == PlayerState.DRIVING_VEHICLE:
			camera_spring.spring_length = SPRING_LEN_CAR
		elif current_state == PlayerState.RIDING_BIKE:
			camera_spring.spring_length = SPRING_LEN_BIKE
		else:
			camera_spring.spring_length = SPRING_LEN_FOOT
		camera.cull_mask = ALL_RENDER_LAYERS
	else:
		camera_spring.spring_length = 0.0
		camera.cull_mask = ALL_RENDER_LAYERS & (~PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN)

	_apply_camera_angles()
	camera.reset_physics_interpolation()


func _apply_camera_angles() -> void:
	if camera_pivot == null:
		return
	var pitch_offset: float = deg_to_rad(-10.0) if is_third_person else 0.0
	camera_pivot.rotation = Vector3(clampf(_pitch + pitch_offset, deg_to_rad(-72.0), deg_to_rad(55.0)), 0.0, 0.0)


func _ensure_avatar_visuals() -> void:
	if visual_root == null:
		return
	if visual_root.get_node_or_null("BodyMesh") == null:
		var body_mi := MeshInstance3D.new()
		body_mi.name = "BodyMesh"
		body_mi.mesh = EntityMeshes.get_player_body_mesh()
		body_mi.layers = PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN
		body_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		visual_root.add_child(body_mi)

	if backpack_slot != null and backpack_slot.get_child_count() == 0:
		var pack_mi := MeshInstance3D.new()
		pack_mi.name = "StarterBackpack"
		pack_mi.mesh = EntityMeshes.get_backpack_mesh()
		pack_mi.layers = PhysicsLayers.RENDER_PLAYER_FIRST_PERSON_HIDDEN
		pack_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		backpack_slot.add_child(pack_mi)


func _find_safe_exit_position(veh: Node3D) -> Vector3:
	var candidates: Array[Vector3] = []
	var exit_marker: Node3D = veh.get_node_or_null("ExitAnchor") as Node3D
	if exit_marker != null:
		candidates.append(exit_marker.global_position)
	candidates.append(veh.to_global(Vector3(-1.35, 0.15, 0.0)))
	candidates.append(veh.to_global(Vector3(1.35, 0.15, 0.0)))
	candidates.append(veh.to_global(Vector3(0.0, 0.15, 1.85)))

	var space: PhysicsDirectSpaceState3D = get_world_3d().direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.34
	shape.height = 1.65

	for pos: Vector3 in candidates:
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, pos + Vector3(0.0, 0.92, 0.0))
		query.collision_mask = PhysicsLayers.WORLD_SOLID
		var hits: Array[Dictionary] = space.intersect_shape(query, 1)
		if hits.is_empty():
			return pos
	return veh.global_position + Vector3(0.0, 0.3, 1.5)
