class_name BicycleController
extends CharacterBody3D
## Controlador da Bicicleta Nômade (Fase 0 / Tier 0): rig articulado (quadro, garfo/guidão, rodas,
## pedivela/pedais, pezinho), física de relevo e cinemática delegadas a BicycleKinematicsHelper,
## step-up, bunny hop, farol noturno funcional e campainha.

const GRAVITY: float = 22.0
const WHEEL_RADIUS: float = BicycleKinematicsHelper.WHEEL_RADIUS
const WHEELBASE: float = BicycleKinematicsHelper.WHEELBASE
const MAX_STEP_HEIGHT: float = 0.26
const HOP_VELOCITY: float = 4.6
const HOP_COOLDOWN: float = 0.65
const COYOTE_TIME: float = 0.08

@export var vehicle_data: VehicleData = null

var rider: Node = null
var forward_speed: float = 0.0
var hop_count: int = 0

var bike_pivot: Node3D = null
var fork_pivot: Node3D = null
var front_wheel_pivot: Node3D = null
var rear_wheel_pivot: Node3D = null
var crank_pivot: Node3D = null
var left_pedal_pivot: Node3D = null
var right_pedal_pivot: Node3D = null
var kickstand_pivot: Node3D = null
var left_grip_anchor: Marker3D = null
var right_grip_anchor: Marker3D = null
var rider_seat_anchor: Marker3D = null
var headlight_spot: SpotLight3D = null
var cargo_crate_mesh: MeshInstance3D = null
var pannier_equipped: bool = false
var pannier_nodes: Array[Node3D] = []

var _kin: BicycleKinematicsHelper = BicycleKinematicsHelper.new()
var _front_ray: RayCast3D = null
var _rear_ray: RayCast3D = null
var _bell_player: AudioStreamPlayer3D = null
var _land_player: AudioStreamPlayer3D = null
var _tire_player: AudioStreamPlayer3D = null
var _tire_surface_key: StringName = &""

var _coyote_timer: float = 0.0
var _hop_cooldown_timer: float = 0.0
var _bell_cooldown: float = 0.0
var _is_night_time: bool = false
var _headlight_override: int = -1 # -1 = automático à noite, 0 = desligado, 1 = ligado

@onready var visual_root: Node3D = %VisualRoot


func _ready() -> void:
	if vehicle_data == null:
		vehicle_data = VehicleData.create_bicycle_default()
	add_to_group(&"interactables")
	collision_layer = PhysicsLayers.VEHICLES
	collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.TERRAIN | PhysicsLayers.PROPS_LOW
	_build_articulated_visuals()
	var rays: Array[RayCast3D] = _kin.create_wheel_raycasts(self)
	_front_ray = rays[0]
	_rear_ray = rays[1]
	_setup_audio()
	Events.time_changed.connect(_on_time_changed)
	_refresh_headlight()


func set_rider(p_rider: Node) -> void:
	rider = p_rider
	if rider == null:
		_headlight_override = -1
		if _tire_player != null and _tire_player.playing:
			_tire_player.stop()
	_refresh_headlight()


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 0.85, 0.0)


func get_interaction_prompt() -> String:
	return "[E] Montar na %s" % vehicle_data.display_name


func can_interact(_actor: Node) -> bool:
	return rider == null


func interact(actor: Node) -> void:
	if rider != null:
		return
	if actor is PlayerController:
		(actor as PlayerController).mount_bike(self)


func get_bike_pivot_world_transform() -> Transform3D:
	return bike_pivot.global_transform if bike_pivot != null else global_transform


func get_rider_seat_world() -> Vector3:
	return rider_seat_anchor.global_position if rider_seat_anchor != null else global_position + Vector3(0.0, 0.94, 0.22)


func get_left_grip_world() -> Vector3:
	return left_grip_anchor.global_position if left_grip_anchor != null else global_position + Vector3(-0.30, 1.04, -0.39)


func get_right_grip_world() -> Vector3:
	return right_grip_anchor.global_position if right_grip_anchor != null else global_position + Vector3(0.30, 1.04, -0.39)


func get_left_pedal_world() -> Vector3:
	return left_pedal_pivot.global_position if left_pedal_pivot != null else global_position + Vector3(-0.14, 0.36, 0.06)


func get_right_pedal_world() -> Vector3:
	return right_pedal_pivot.global_position if right_pedal_pivot != null else global_position + Vector3(0.14, 0.36, 0.06)


func get_visual_pitch() -> float:
	return _kin.visual_pitch


func get_visual_lean() -> float:
	return _kin.visual_lean


func get_pedal_effort() -> float:
	return _kin.pedal_effort


func get_crank_angle() -> float:
	return _kin.crank_angle


func get_landing_squat() -> float:
	return _kin.landing_squat


func get_visual_ground_y() -> float:
	return _kin.visual_ground_y


func get_slope_rad() -> float:
	return _kin.slope_rad


func get_last_mid_ground_y() -> float:
	return _kin.last_mid_ground_y


func has_ground_sample() -> bool:
	return _kin.has_ground_sample


func is_tire_dust_active() -> bool:
	return _kin.dust_active


func get_dust_particles() -> CPUParticles3D:
	return _kin.dust_particles


func is_headlight_on() -> bool:
	return headlight_spot != null and headlight_spot.visible


func set_headlight_enabled(enabled: bool) -> void:
	_headlight_override = 1 if enabled else 0
	_refresh_headlight()


func toggle_headlight() -> bool:
	var next_on: bool = not is_headlight_on()
	set_headlight_enabled(next_on)
	return next_on


func set_delivery_cargo_visible(enabled: bool) -> void:
	if cargo_crate_mesh != null:
		cargo_crate_mesh.visible = enabled


func is_delivery_cargo_visible() -> bool:
	return cargo_crate_mesh != null and cargo_crate_mesh.visible


func set_pannier_equipped(enabled: bool) -> void:
	BikeAccessoriesHelper.set_pannier_visible(self, enabled)


func ring_bell() -> void:
	if _bell_cooldown > 0.0:
		return
	_bell_cooldown = 0.38
	if _bell_player != null:
		_bell_player.play()
	Events.bike_bell_rung.emit(global_position)


func _physics_process(delta: float) -> void:
	if _bell_cooldown > 0.0:
		_bell_cooldown = maxf(_bell_cooldown - delta, 0.0)
	if rider != null:
		return

	# Sem piloto: desacelera suavemente, mantém pitch do terreno e apoia no pezinho quando parada
	forward_speed = move_toward(forward_speed, 0.0, vehicle_data.brake_deceleration * delta)
	var forward: Vector3 = -global_transform.basis.z
	velocity.x = forward.x * forward_speed
	velocity.z = forward.z * forward_speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = minf(velocity.y, 0.0)
	move_and_slide()

	_kin.sample_ground(self, _front_ray, _rear_ray)
	var parked: bool = (is_on_floor() or _kin.has_ground_sample) and absf(forward_speed) < 0.35
	_kin.update_kinematics(self, delta, 0.0, 0.0, false, parked, null, _front_ray, _rear_ray, _land_player)
	_update_tire_audio(is_on_floor() or _kin.has_ground_sample, null)


## Passo de direção chamado pelo PlayerController quando em PlayerState.RIDING_BIKE.
func drive_step(
	throttle: float,
	steer: float,
	braking: bool,
	delta: float,
	surface_mask: SurfaceMask,
	stamina_mult: float = 1.0,
	hop_pressed: bool = false
) -> void:
	_kin.sample_ground(self, _front_ray, _rear_ray)

	var surface_mult: float = _surface_speed_multiplier(surface_mask)
	var max_spd: float = vehicle_data.max_speed_mps * surface_mult * stamina_mult
	forward_speed = _kin.compute_drive_speed(
		forward_speed, throttle, braking, delta, max_spd, vehicle_data.acceleration, vehicle_data.brake_deceleration
	)

	var steer_factor: float = clampf(absf(forward_speed) / 2.2, 0.35, 1.0)
	var dir_sign: float = -1.0 if forward_speed < -0.15 else 1.0
	rotate_y(steer * vehicle_data.steer_speed_rad * steer_factor * dir_sign * delta)

	var was_floor: bool = is_on_floor()
	if was_floor:
		_coyote_timer = COYOTE_TIME
		if _hop_cooldown_timer > 0.0:
			_hop_cooldown_timer = maxf(_hop_cooldown_timer - delta, 0.0)
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)

	var forward: Vector3 = -global_transform.basis.z
	velocity.x = forward.x * forward_speed
	velocity.z = forward.z * forward_speed

	var did_hop: bool = false
	if hop_pressed and _coyote_timer > 0.0 and _hop_cooldown_timer <= 0.0:
		velocity.y = HOP_VELOCITY
		_coyote_timer = 0.0
		_hop_cooldown_timer = HOP_COOLDOWN
		hop_count += 1
		did_hop = true
		_kin.trigger_hop()
	elif not was_floor:
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	var wish_vel_xz := Vector3(velocity.x, 0.0, velocity.z)
	move_and_slide()

	if was_floor and not did_hop and absf(forward_speed) > 0.20:
		var climbed: float = StepClimbHelper.try_step_up(self, wish_vel_xz, delta, MAX_STEP_HEIGHT, 0.16)
		if climbed > 0.0:
			_kin.visual_step_offset_y = clampf(_kin.visual_step_offset_y - climbed, -0.32, 0.0)

	var actual_forward_spd: float = Vector3(velocity.x, 0.0, velocity.z).dot(forward)
	if absf(actual_forward_spd) < absf(forward_speed) * 0.5 and get_slide_collision_count() > 0:
		forward_speed = actual_forward_spd

	_kin.update_kinematics(self, delta, throttle, steer, braking, false, surface_mask, _front_ray, _rear_ray, _land_player)
	_update_tire_audio(is_on_floor() or _kin.has_ground_sample, surface_mask)


func _update_tire_audio(on_ground: bool, surface_mask: SurfaceMask) -> void:
	if _tire_player == null:
		return
	var spd: float = absf(forward_speed)
	if rider == null or not on_ground or spd < 0.75:
		if _tire_player.playing:
			_tire_player.stop()
		return
	var surf_key: StringName = ProceduralAudioBank.resolve_surface_sound_key(
		get_world_3d(), global_position, surface_mask
	)
	if surf_key != _tire_surface_key or _tire_player.stream == null:
		_tire_surface_key = surf_key
		_tire_player.stream = ProceduralAudioBank.get_bike_tire_loop(surf_key)
	var spd_t: float = clampf((spd - 0.75) / maxf(vehicle_data.max_speed_mps, 1.0), 0.0, 1.0)
	_tire_player.volume_db = lerpf(-32.0, -16.5, spd_t)
	_tire_player.pitch_scale = lerpf(0.84, 1.24, spd_t)
	if not _tire_player.playing:
		_tire_player.play()


func _surface_speed_multiplier(mask: SurfaceMask) -> float:
	if mask == null:
		return 1.0
	var surf: int = mask.get_surface_at(global_position.x, global_position.z)
	if surf == SurfaceMask.SurfaceType.WATER and global_position.y >= ValleyLayout.WATER_Y + 1.5:
		return 1.0
	match surf:
		SurfaceMask.SurfaceType.ASPHALT, SurfaceMask.SurfaceType.CAMP_PAD_OR_BUILDING:
			return 1.0
		SurfaceMask.SurfaceType.DIRT_ROAD:
			return 0.86
		SurfaceMask.SurfaceType.SAND_BANK:
			return 0.65
		_:
			return 0.72


func _on_time_changed(_day: int, hour: float) -> void:
	_is_night_time = hour >= 18.5 or hour <= 6.0
	_refresh_headlight()


func _refresh_headlight() -> void:
	if headlight_spot == null:
		return
	if rider == null:
		headlight_spot.visible = false
		return
	if _headlight_override == 1:
		headlight_spot.visible = true
	elif _headlight_override == 0:
		headlight_spot.visible = false
	else:
		headlight_spot.visible = _is_night_time


func _setup_audio() -> void:
	_bell_player = AudioStreamPlayer3D.new()
	_bell_player.name = "BellAudio"
	_bell_player.bus = &"SFX"
	_bell_player.stream = ProceduralAudioBank.get_bike_bell_stream()
	_bell_player.volume_db = -6.0
	_bell_player.unit_size = 8.0
	_bell_player.max_distance = 36.0
	add_child(_bell_player)

	_land_player = AudioStreamPlayer3D.new()
	_land_player.name = "LandingAudio"
	_land_player.bus = &"SFX"
	_land_player.stream = ProceduralAudioBank.get_hop_land_stream()
	_land_player.volume_db = -10.0
	_land_player.unit_size = 6.0
	_land_player.max_distance = 24.0
	add_child(_land_player)

	_tire_player = AudioStreamPlayer3D.new()
	_tire_player.name = "TireAudio"
	_tire_player.bus = &"SFX"
	_tire_player.volume_db = -26.0
	_tire_player.unit_size = 5.0
	_tire_player.max_distance = 18.0
	add_child(_tire_player)


func _build_articulated_visuals() -> void:
	if visual_root == null or bike_pivot != null:
		return

	bike_pivot = Node3D.new()
	bike_pivot.name = "BikePivot"
	visual_root.add_child(bike_pivot)

	var frame_mi := MeshInstance3D.new()
	frame_mi.name = "FrameMesh"
	frame_mi.mesh = EntityMeshes.get_bicycle_frame_mesh()
	bike_pivot.add_child(frame_mi)

	rider_seat_anchor = Marker3D.new()
	rider_seat_anchor.name = "RiderSeatAnchor"
	rider_seat_anchor.position = Vector3(0.0, 0.94, 0.22)
	bike_pivot.add_child(rider_seat_anchor)

	rear_wheel_pivot = Node3D.new()
	rear_wheel_pivot.name = "RearWheelPivot"
	rear_wheel_pivot.position = Vector3(0.0, WHEEL_RADIUS, WHEELBASE * 0.5)
	bike_pivot.add_child(rear_wheel_pivot)
	var rear_mi := MeshInstance3D.new()
	rear_mi.name = "RearWheelMesh"
	rear_mi.mesh = EntityMeshes.get_bicycle_wheel_mesh()
	rear_wheel_pivot.add_child(rear_mi)

	crank_pivot = Node3D.new()
	crank_pivot.name = "CrankPivot"
	crank_pivot.position = Vector3(0.0, 0.36, 0.06)
	crank_pivot.rotation.x = _kin.crank_angle
	bike_pivot.add_child(crank_pivot)
	var crank_mi := MeshInstance3D.new()
	crank_mi.name = "CrankMesh"
	crank_mi.mesh = EntityMeshes.get_bicycle_crank_mesh()
	crank_pivot.add_child(crank_mi)

	left_pedal_pivot = Node3D.new()
	left_pedal_pivot.name = "LeftPedalPivot"
	left_pedal_pivot.position = Vector3(-0.14, 0.14, 0.0)
	left_pedal_pivot.rotation.x = -_kin.crank_angle
	crank_pivot.add_child(left_pedal_pivot)
	var lp_mi := MeshInstance3D.new()
	lp_mi.name = "LeftPedalMesh"
	lp_mi.mesh = EntityMeshes.get_bicycle_pedal_mesh()
	left_pedal_pivot.add_child(lp_mi)

	right_pedal_pivot = Node3D.new()
	right_pedal_pivot.name = "RightPedalPivot"
	right_pedal_pivot.position = Vector3(0.14, -0.14, 0.0)
	right_pedal_pivot.rotation.x = -_kin.crank_angle
	crank_pivot.add_child(right_pedal_pivot)
	var rp_mi := MeshInstance3D.new()
	rp_mi.name = "RightPedalMesh"
	rp_mi.mesh = EntityMeshes.get_bicycle_pedal_mesh()
	right_pedal_pivot.add_child(rp_mi)

	fork_pivot = Node3D.new()
	fork_pivot.name = "ForkPivot"
	fork_pivot.position = Vector3(0.0, 0.72, -0.46)
	bike_pivot.add_child(fork_pivot)
	var fork_mi := MeshInstance3D.new()
	fork_mi.name = "ForkHandlebarMesh"
	fork_mi.mesh = EntityMeshes.get_bicycle_fork_handlebar_mesh()
	fork_pivot.add_child(fork_mi)

	left_grip_anchor = Marker3D.new()
	left_grip_anchor.name = "LeftGripAnchor"
	left_grip_anchor.position = Vector3(-0.29, 0.32, 0.065)
	fork_pivot.add_child(left_grip_anchor)

	right_grip_anchor = Marker3D.new()
	right_grip_anchor.name = "RightGripAnchor"
	right_grip_anchor.position = Vector3(0.29, 0.32, 0.065)
	fork_pivot.add_child(right_grip_anchor)

	front_wheel_pivot = Node3D.new()
	front_wheel_pivot.name = "FrontWheelPivot"
	front_wheel_pivot.position = Vector3(0.0, WHEEL_RADIUS - 0.72, -WHEELBASE * 0.5 + 0.46)
	fork_pivot.add_child(front_wheel_pivot)
	var front_mi := MeshInstance3D.new()
	front_mi.name = "FrontWheelMesh"
	front_mi.mesh = EntityMeshes.get_bicycle_wheel_mesh()
	front_wheel_pivot.add_child(front_mi)

	headlight_spot = SpotLight3D.new()
	headlight_spot.name = "HeadlightSpot"
	headlight_spot.position = Vector3(0.0, 0.21, -0.10)
	headlight_spot.rotation = Vector3(deg_to_rad(-8.0), 0.0, 0.0)
	headlight_spot.light_color = Color(1.0, 0.93, 0.74)
	headlight_spot.light_energy = 4.6
	headlight_spot.spot_range = 28.0
	headlight_spot.spot_angle = 42.0
	headlight_spot.shadow_enabled = false
	headlight_spot.distance_fade_enabled = true
	headlight_spot.distance_fade_begin = 46.0
	headlight_spot.visible = false
	fork_pivot.add_child(headlight_spot)

	kickstand_pivot = Node3D.new()
	kickstand_pivot.name = "KickstandPivot"
	kickstand_pivot.position = Vector3(-0.07, 0.30, 0.26)
	kickstand_pivot.rotation = Vector3(deg_to_rad(-82.0), 0.0, 0.0)
	bike_pivot.add_child(kickstand_pivot)
	var ks_mi := MeshInstance3D.new()
	ks_mi.name = "KickstandMesh"
	ks_mi.mesh = EntityMeshes.get_bicycle_kickstand_mesh()
	kickstand_pivot.add_child(ks_mi)

	_kin.build_dust_particles(bike_pivot)
	BikeAccessoriesHelper.build_accessories(self)
