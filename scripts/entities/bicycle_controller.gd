class_name BicycleController
extends CharacterBody3D
## Controlador da Bicicleta Nômade (Fase 0 / Tier 0): rig articulado (quadro, garfo/guidão, rodas,
## pedivela/pedais, pezinho), alinhamento de pitch por 2 raycasts TERRAIN, step-up, bunny hop,
## farol noturno funcional e campainha.

const GRAVITY: float = 22.0
const REVERSE_SPEED_FACTOR: float = 0.32
const COAST_DECEL: float = 4.2
const WHEEL_RADIUS: float = 0.34
const WHEELBASE: float = 1.12
const MAX_STEP_HEIGHT: float = 0.26
const HOP_VELOCITY: float = 4.6
const HOP_COOLDOWN: float = 0.65
const COYOTE_TIME: float = 0.08
const KICKSTAND_LEAN_RAD: float = 0.14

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

var _front_ray: RayCast3D = null
var _rear_ray: RayCast3D = null
var _bell_player: AudioStreamPlayer3D = null
var _land_player: AudioStreamPlayer3D = null
var _tire_player: AudioStreamPlayer3D = null
var _tire_surface_key: StringName = &""

var _visual_pitch: float = 0.0
var _visual_lean: float = 0.0
var _visual_ground_y: float = 0.0
var _visual_step_offset_y: float = 0.0
var _landing_squat: float = 0.0
var _landing_squat_vel: float = 0.0
var _steer_angle: float = 0.0
var _wheel_angle: float = 0.0
var _crank_angle: float = 0.35
var _kickstand_deploy: float = 0.0
var _coyote_timer: float = 0.0
var _hop_cooldown_timer: float = 0.0
var _bell_cooldown: float = 0.0
var _was_on_floor: bool = true
var _prev_vy: float = 0.0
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
	_setup_wheel_raycasts()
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
	return _visual_pitch


func get_visual_lean() -> float:
	return _visual_lean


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

	var parked: bool = is_on_floor() and absf(forward_speed) < 0.35
	_update_visual_kinematics(delta, 0.0, 0.0, parked, null)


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
	var surface_mult: float = _surface_speed_multiplier(surface_mask)
	var max_spd: float = vehicle_data.max_speed_mps * surface_mult * stamina_mult

	# Freio com S quando em movimento para frente (ou braking simulado); ré só quando quase parada
	var s_braking: bool = (throttle < -0.05 and forward_speed > 0.35)
	if braking or s_braking:
		forward_speed = move_toward(forward_speed, 0.0, vehicle_data.brake_deceleration * delta)
	elif throttle > 0.05:
		forward_speed = move_toward(forward_speed, max_spd * throttle, vehicle_data.acceleration * delta)
	elif throttle < -0.05:
		forward_speed = move_toward(
			forward_speed,
			max_spd * REVERSE_SPEED_FACTOR * throttle,
			vehicle_data.acceleration * 0.85 * delta
		)
	else:
		forward_speed = move_toward(forward_speed, 0.0, COAST_DECEL * delta)

	# Direção proporcional à velocidade (mantém manobrabilidade em baixa velocidade)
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
		_visual_pitch = clampf(_visual_pitch + 0.14, deg_to_rad(-32.0), deg_to_rad(32.0))
	elif not was_floor:
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	var wish_vel_xz := Vector3(velocity.x, 0.0, velocity.z)
	move_and_slide()

	# Step-up suave em degraus baixos (decks de madeira de 0.16 m e bordas até 0.26 m)
	if was_floor and not did_hop and absf(forward_speed) > 0.20:
		var climbed: float = StepClimbHelper.try_step_up(self, wish_vel_xz, delta, MAX_STEP_HEIGHT, 0.16)
		if climbed > 0.0:
			_visual_step_offset_y = clampf(_visual_step_offset_y - climbed, -0.32, 0.0)

	# Atualiza velocidade real caso tenha colidido de frente contra parede/árvore alta
	var actual_forward_spd: float = Vector3(velocity.x, 0.0, velocity.z).dot(forward)
	if absf(actual_forward_spd) < absf(forward_speed) * 0.5 and get_slide_collision_count() > 0:
		forward_speed = actual_forward_spd

	_update_visual_kinematics(delta, throttle, steer, false, surface_mask)


func _update_visual_kinematics(
	delta: float, throttle: float, steer: float, parked_kickstand: bool, surface_mask: SurfaceMask
) -> void:
	if bike_pivot == null:
		return

	var on_floor: bool = is_on_floor()

	# Aterrissagem após bunny hop ou lombada: compressão visual elástica + som curto
	if on_floor and not _was_on_floor and _prev_vy < -1.6:
		var impact: float = clampf(-_prev_vy / 9.5, 0.12, 1.0)
		_landing_squat = maxf(_landing_squat, impact * 0.095)
		_landing_squat_vel = 0.0
		if _land_player != null:
			_land_player.volume_db = lerpf(-16.0, -7.0, impact)
			_land_player.play()
	_was_on_floor = on_floor
	_prev_vy = velocity.y

	_landing_squat_vel += (-_landing_squat * 130.0 - _landing_squat_vel * 16.0) * delta
	_landing_squat = clampf(_landing_squat + _landing_squat_vel * delta, -0.02, 0.13)
	_visual_step_offset_y = lerpf(_visual_step_offset_y, 0.0, clampf(delta * 14.0, 0.0, 1.0))

	# 1) Alinhamento de pitch ao relevo via 2 raycasts na camada TERRAIN
	var target_pitch: float = 0.0
	var target_ground_off: float = 0.0
	if _front_ray != null and _rear_ray != null:
		_front_ray.force_raycast_update()
		_rear_ray.force_raycast_update()
		var f_hit: bool = _front_ray.is_colliding()
		var r_hit: bool = _rear_ray.is_colliding()
		if on_floor and f_hit and r_hit:
			var fy: float = _front_ray.get_collision_point().y
			var ry: float = _rear_ray.get_collision_point().y
			target_pitch = clampf(atan2(fy - ry, WHEELBASE), deg_to_rad(-32.0), deg_to_rad(32.0))
			var mid_y: float = (fy + ry) * 0.5
			target_ground_off = clampf(mid_y - global_position.y, -0.14, 0.14)
		elif not on_floor:
			target_pitch = clampf(velocity.y * 0.038, deg_to_rad(-16.0), deg_to_rad(20.0))

	var pitch_rate: float = clampf(delta * (10.5 if on_floor else 6.0), 0.0, 1.0)
	_visual_pitch = lerpf(_visual_pitch, target_pitch, pitch_rate)
	_visual_ground_y = lerpf(_visual_ground_y, target_ground_off, clampf(delta * 12.0, 0.0, 1.0))

	# 2) Inclinação lateral (lean nas curvas OU pezinho quando estacionada)
	var target_lean: float = 0.0
	if parked_kickstand:
		target_lean = KICKSTAND_LEAN_RAD
	elif rider != null:
		var speed_ratio: float = clampf(absf(forward_speed) / maxf(vehicle_data.max_speed_mps, 1.0), 0.0, 1.0)
		var dir_sign: float = -1.0 if forward_speed < -0.15 else 1.0
		var air_damp: float = 1.0 if on_floor else 0.45
		target_lean = clampf(steer * speed_ratio * dir_sign * 0.25 * air_damp, -0.27, 0.27)
	_visual_lean = lerpf(_visual_lean, target_lean, clampf(delta * 8.0, 0.0, 1.0))

	bike_pivot.position = Vector3(0.0, _visual_ground_y + _visual_step_offset_y - _landing_squat, 0.0)
	bike_pivot.rotation = Vector3(_visual_pitch, 0.0, _visual_lean)

	# 3) Pezinho articulado
	var target_ks: float = 1.0 if parked_kickstand else 0.0
	_kickstand_deploy = lerpf(_kickstand_deploy, target_ks, clampf(delta * 9.0, 0.0, 1.0))
	if kickstand_pivot != null:
		# Recolhido: dobrado para trás junto ao garfo traseiro; apoiado: estendido para baixo/esquerda
		kickstand_pivot.rotation = Vector3(
			lerpf(deg_to_rad(-82.0), deg_to_rad(-6.0), _kickstand_deploy),
			0.0,
			lerpf(0.0, deg_to_rad(-24.0), _kickstand_deploy)
		)

	# 4) Garfo + guidão acompanhando esterço
	var target_steer: float = steer * deg_to_rad(26.0)
	_steer_angle = lerpf(_steer_angle, target_steer, clampf(delta * 12.0, 0.0, 1.0))
	if fork_pivot != null:
		fork_pivot.rotation = Vector3(0.0, _steer_angle, 0.0)

	# 5) Rotação das rodas pela distância percorrida (-X gira topo para frente -Z)
	var dist_step: float = forward_speed * delta
	_wheel_angle = wrapf(_wheel_angle - dist_step / WHEEL_RADIUS, -TAU, TAU)
	if front_wheel_pivot != null:
		front_wheel_pivot.rotation.x = _wheel_angle
	if rear_wheel_pivot != null:
		rear_wheel_pivot.rotation.x = _wheel_angle

	# 6) Pedivela gira ao pedalar; pedais contra-rotacionam para permanecerem horizontais
	if rider != null and throttle > 0.05 and forward_speed > 0.15:
		var crank_rate: float = (forward_speed / WHEEL_RADIUS) * 0.62
		_crank_angle = wrapf(_crank_angle - crank_rate * delta, -TAU, TAU)
	if crank_pivot != null:
		crank_pivot.rotation.x = _crank_angle
	if left_pedal_pivot != null:
		left_pedal_pivot.rotation.x = -_crank_angle
	if right_pedal_pivot != null:
		right_pedal_pivot.rotation.x = -_crank_angle

	# 7) Som contínuo suave de pneu variando por superfície (SurfaceMask + ponte/decks)
	_update_tire_audio(on_floor, surface_mask)


func _update_tire_audio(on_floor: bool, surface_mask: SurfaceMask) -> void:
	if _tire_player == null:
		return
	var spd: float = absf(forward_speed)
	if rider == null or not on_floor or spd < 0.75:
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


func _setup_wheel_raycasts() -> void:
	_front_ray = RayCast3D.new()
	_front_ray.name = "FrontWheelRay"
	_front_ray.position = Vector3(0.0, 0.90, -WHEELBASE * 0.5)
	_front_ray.target_position = Vector3(0.0, -1.65, 0.0)
	_front_ray.collision_mask = PhysicsLayers.TERRAIN
	_front_ray.exclude_parent = true
	_front_ray.enabled = true
	add_child(_front_ray)

	_rear_ray = RayCast3D.new()
	_rear_ray.name = "RearWheelRay"
	_rear_ray.position = Vector3(0.0, 0.90, WHEELBASE * 0.5)
	_rear_ray.target_position = Vector3(0.0, -1.65, 0.0)
	_rear_ray.collision_mask = PhysicsLayers.TERRAIN
	_rear_ray.exclude_parent = true
	_rear_ray.enabled = true
	add_child(_rear_ray)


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

	# Roda traseira
	rear_wheel_pivot = Node3D.new()
	rear_wheel_pivot.name = "RearWheelPivot"
	rear_wheel_pivot.position = Vector3(0.0, WHEEL_RADIUS, WHEELBASE * 0.5)
	bike_pivot.add_child(rear_wheel_pivot)
	var rear_mi := MeshInstance3D.new()
	rear_mi.name = "RearWheelMesh"
	rear_mi.mesh = EntityMeshes.get_bicycle_wheel_mesh()
	rear_wheel_pivot.add_child(rear_mi)

	# Pedivela + pedais contra-rotacionados
	crank_pivot = Node3D.new()
	crank_pivot.name = "CrankPivot"
	crank_pivot.position = Vector3(0.0, 0.36, 0.06)
	crank_pivot.rotation.x = _crank_angle
	bike_pivot.add_child(crank_pivot)
	var crank_mi := MeshInstance3D.new()
	crank_mi.name = "CrankMesh"
	crank_mi.mesh = EntityMeshes.get_bicycle_crank_mesh()
	crank_pivot.add_child(crank_mi)

	left_pedal_pivot = Node3D.new()
	left_pedal_pivot.name = "LeftPedalPivot"
	left_pedal_pivot.position = Vector3(-0.14, 0.14, 0.0)
	left_pedal_pivot.rotation.x = -_crank_angle
	crank_pivot.add_child(left_pedal_pivot)
	var lp_mi := MeshInstance3D.new()
	lp_mi.name = "LeftPedalMesh"
	lp_mi.mesh = EntityMeshes.get_bicycle_pedal_mesh()
	left_pedal_pivot.add_child(lp_mi)

	right_pedal_pivot = Node3D.new()
	right_pedal_pivot.name = "RightPedalPivot"
	right_pedal_pivot.position = Vector3(0.14, -0.14, 0.0)
	right_pedal_pivot.rotation.x = -_crank_angle
	crank_pivot.add_child(right_pedal_pivot)
	var rp_mi := MeshInstance3D.new()
	rp_mi.name = "RightPedalMesh"
	rp_mi.mesh = EntityMeshes.get_bicycle_pedal_mesh()
	right_pedal_pivot.add_child(rp_mi)

	# Garfo + guidão + manoplas + farol + roda dianteira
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

	# Pezinho articulado (inicia recolhido para pose limpa na galeria)
	kickstand_pivot = Node3D.new()
	kickstand_pivot.name = "KickstandPivot"
	kickstand_pivot.position = Vector3(-0.07, 0.30, 0.26)
	kickstand_pivot.rotation = Vector3(deg_to_rad(-82.0), 0.0, 0.0)
	bike_pivot.add_child(kickstand_pivot)
	var ks_mi := MeshInstance3D.new()
	ks_mi.name = "KickstandMesh"
	ks_mi.mesh = EntityMeshes.get_bicycle_kickstand_mesh()
	kickstand_pivot.add_child(ks_mi)

	# Caixote visível acoplado ao bagageiro traseiro durante bicos de entrega
	cargo_crate_mesh = MeshInstance3D.new()
	cargo_crate_mesh.name = "DeliveryCargoCrate"
	cargo_crate_mesh.mesh = EntityMeshes.get_delivery_crate_mesh()
	cargo_crate_mesh.position = Vector3(0.0, 0.75, 0.56)
	cargo_crate_mesh.visible = false
	bike_pivot.add_child(cargo_crate_mesh)
