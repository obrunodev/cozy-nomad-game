class_name BicycleKinematicsHelper
extends RefCounted
## Encapsula alinhamento ao relevo por 2 raycasts, física suave de aclive/declive,
## resposta visual articulada (pitch, ground offset, nose dive, pedivela, lean) e poeira dos pneus.

const WHEEL_RADIUS: float = 0.34
const WHEELBASE: float = 1.12
const MAX_PITCH_RAD: float = 0.593412 # 34 graus
const MAX_GROUND_GAP: float = 0.48
const KICKSTAND_LEAN_RAD: float = 0.14
const COAST_BASE_DECEL: float = 0.75
const COAST_SPEED_DRAG: float = 0.14
const GRAVITY_GRADE_ACCEL: float = 18.0
const MAX_DOWNHILL_BONUS: float = 0.25
const MAX_UPHILL_PENALTY: float = 0.24
const BRAKE_NOSE_DIVE_RAD: float = 0.062832 # ~3.6 graus

var visual_pitch: float = 0.0
var terrain_pitch: float = 0.0
var visual_lean: float = 0.0
var visual_ground_y: float = 0.0
var visual_step_offset_y: float = 0.0
var landing_squat: float = 0.0
var landing_squat_vel: float = 0.0
var steer_angle: float = 0.0
var wheel_angle: float = 0.0
var crank_angle: float = 0.35
var pedal_effort: float = 0.0
var kickstand_deploy: float = 0.0
var slope_rad: float = 0.0
var last_mid_ground_y: float = 0.0
var has_ground_sample: bool = false
var in_bunny_hop: bool = false
var dust_particles: CPUParticles3D = null
var dust_active: bool = false

var _brake_dive: float = 0.0
var _air_time: float = 0.0
var _was_on_floor: bool = true
var _prev_vy: float = 0.0
var _dust_mat: StandardMaterial3D = null
var _dust_surface: int = -1


## Cria os dois raycasts dianteiro/traseiro cobrindo relevo e sólidos (decks, rampas, pontes).
func create_wheel_raycasts(bike: BicycleController) -> Array[RayCast3D]:
	var rays: Array[RayCast3D] = []
	var names: Array[String] = ["FrontWheelRay", "RearWheelRay"]
	var z_offsets: Array[float] = [-WHEELBASE * 0.5, WHEELBASE * 0.5]
	for i: int in 2:
		var ray := RayCast3D.new()
		ray.name = names[i]
		ray.position = Vector3(0.0, 1.05, z_offsets[i])
		ray.target_position = Vector3(0.0, -2.2, 0.0)
		ray.collision_mask = PhysicsLayers.TERRAIN | PhysicsLayers.WORLD_SOLID
		ray.exclude_parent = true
		ray.enabled = true
		bike.add_child(ray)
		rays.append(ray)
	return rays


## Cria o emissor leve de poeira atrás do pneu traseiro (sem sombra, respeitando headless).
func build_dust_particles(bike_pivot: Node3D) -> void:
	if bike_pivot == null or dust_particles != null:
		return
	var puff := BoxMesh.new()
	puff.size = Vector3(0.055, 0.055, 0.055)
	_dust_mat = StandardMaterial3D.new()
	_dust_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_dust_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_dust_mat.albedo_color = Color(0.68, 0.56, 0.42, 0.42)
	puff.material = _dust_mat

	dust_particles = CPUParticles3D.new()
	dust_particles.name = "TireDustParticles"
	dust_particles.position = Vector3(0.0, 0.06, WHEELBASE * 0.5 + 0.14)
	dust_particles.emitting = false
	dust_particles.amount = 14
	dust_particles.lifetime = 0.42
	dust_particles.local_coords = false
	dust_particles.mesh = puff
	dust_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	dust_particles.emission_sphere_radius = 0.08
	dust_particles.direction = Vector3(0.0, 0.35, 1.0)
	dust_particles.spread = 26.0
	dust_particles.gravity = Vector3(0.0, 0.85, 0.0)
	dust_particles.initial_velocity_min = 0.45
	dust_particles.initial_velocity_max = 1.35
	dust_particles.scale_amount_min = 0.65
	dust_particles.scale_amount_max = 1.30
	dust_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bike_pivot.add_child(dust_particles)


## Amostra os dois raycasts para obter inclinação e altura média do solo sem exigir is_on_floor().
func sample_ground(bike: BicycleController, front_ray: RayCast3D, rear_ray: RayCast3D) -> void:
	if front_ray == null or rear_ray == null:
		has_ground_sample = false
		return
	front_ray.force_raycast_update()
	rear_ray.force_raycast_update()
	if front_ray.is_colliding() and rear_ray.is_colliding():
		var fy: float = front_ray.get_collision_point().y
		var ry: float = rear_ray.get_collision_point().y
		var mid_y: float = (fy + ry) * 0.5
		var gap: float = bike.global_position.y - mid_y
		if gap <= MAX_GROUND_GAP and gap >= -0.45:
			slope_rad = clampf(atan2(fy - ry, WHEELBASE), -MAX_PITCH_RAD, MAX_PITCH_RAD)
			last_mid_ground_y = mid_y
			has_ground_sample = true
			return
	has_ground_sample = false


## Registra início do bunny hop para liberar o pitch aéreo durante o salto.
func trigger_hop() -> void:
	in_bunny_hop = true
	_air_time = 0.0
	terrain_pitch = clampf(terrain_pitch + 0.14, -MAX_PITCH_RAD, MAX_PITCH_RAD)
	visual_pitch = clampf(terrain_pitch + _brake_dive, -MAX_PITCH_RAD, MAX_PITCH_RAD)


## Calcula a nova velocidade escalar considerando inclinação do relevo (embalo em descida, resistência leve em subida).
func compute_drive_speed(
	forward_speed: float,
	throttle: float,
	braking: bool,
	delta: float,
	max_spd: float,
	accel: float,
	brake_decel: float
) -> float:
	var on_slope: bool = has_ground_sample and not in_bunny_hop
	var grade: float = -sin(slope_rad) if on_slope else 0.0
	var gravity_acc: float = grade * GRAVITY_GRADE_ACCEL
	var downhill_t: float = clampf(maxf(grade, 0.0) / 0.20, 0.0, 1.0)
	var uphill_t: float = clampf(maxf(-grade - 0.03, 0.0) / 0.35, 0.0, 1.0)
	var slope_max_spd: float = max_spd * (1.0 - MAX_UPHILL_PENALTY * uphill_t) * (1.0 + MAX_DOWNHILL_BONUS * downhill_t)

	var s_braking: bool = (throttle < -0.05 and forward_speed > 0.35)
	if braking or s_braking:
		return move_toward(forward_speed, 0.0, brake_decel * delta)

	if throttle > 0.05:
		var target_spd: float = slope_max_spd * throttle
		var acc_rate: float = accel * (1.0 - 0.28 * uphill_t + 0.25 * downhill_t)
		if forward_speed <= target_spd:
			return move_toward(forward_speed, target_spd, acc_rate * delta)
		return move_toward(forward_speed, target_spd, 2.6 * delta)

	if throttle < -0.05:
		return move_toward(forward_speed, max_spd * 0.32 * throttle, accel * 0.85 * delta)

	# Coasting: conserva embalo gravitacional em descidas e freia naturalmente em subidas sem recuar
	if forward_speed < -0.05:
		return move_toward(forward_speed, 0.0, 4.2 * delta)
	var drag: float = COAST_BASE_DECEL + COAST_SPEED_DRAG * forward_speed
	var next_spd: float = forward_speed + (gravity_acc - drag) * delta
	if next_spd > slope_max_spd:
		next_spd = move_toward(next_spd, slope_max_spd, 2.8 * delta)
	return maxf(next_spd, 0.0)


## Atualiza suspensão, pitch real, lean, pedivela, rodas, pezinho e poeira em taxa independente de FPS.
func update_kinematics(
	bike: BicycleController,
	delta: float,
	throttle: float,
	steer: float,
	braking: bool,
	parked_kickstand: bool,
	surface_mask: SurfaceMask,
	front_ray: RayCast3D,
	rear_ray: RayCast3D,
	land_player: AudioStreamPlayer3D
) -> void:
	if bike.bike_pivot == null:
		return

	var on_floor: bool = bike.is_on_floor()
	var was_airborne: bool = _air_time > 0.10 or in_bunny_hop
	if on_floor and not _was_on_floor and was_airborne and _prev_vy < -1.6:
		var impact: float = clampf(-_prev_vy / 9.5, 0.15, 1.0)
		landing_squat = maxf(landing_squat, impact * 0.095)
		landing_squat_vel = 0.0
		if land_player != null:
			land_player.volume_db = lerpf(-16.0, -7.0, impact)
			land_player.play()

	if on_floor:
		_air_time = 0.0
		in_bunny_hop = false
	else:
		_air_time += delta
	_was_on_floor = on_floor
	_prev_vy = bike.velocity.y

	landing_squat_vel += (-landing_squat * 130.0 - landing_squat_vel * 16.0) * delta
	landing_squat = clampf(landing_squat + landing_squat_vel * delta, -0.02, 0.13)
	visual_step_offset_y = lerpf(visual_step_offset_y, 0.0, 1.0 - exp(-14.0 * delta))

	# 1) Alinhamento contínuo por raycasts em subidas, descidas e cristas (pitch aéreo só em saltos/quedas reais)
	sample_ground(bike, front_ray, rear_ray)
	var grounded_rays: bool = has_ground_sample and not in_bunny_hop
	var target_pitch: float = 0.0
	var target_ground_off: float = 0.0
	if grounded_rays:
		target_pitch = slope_rad
		target_ground_off = clampf(last_mid_ground_y - bike.global_position.y, -0.36, 0.28)
	elif not on_floor:
		target_pitch = clampf(bike.velocity.y * 0.042, deg_to_rad(-18.0), deg_to_rad(22.0))

	var is_braking_hard: bool = (
		bike.rider != null
		and (braking or (throttle < -0.05 and bike.forward_speed > 0.35))
		and bike.forward_speed > 1.2
		and (on_floor or grounded_rays)
	)
	var dive_t: float = clampf(bike.forward_speed / maxf(bike.vehicle_data.max_speed_mps, 1.0), 0.0, 1.0)
	var target_dive: float = -BRAKE_NOSE_DIVE_RAD * dive_t if is_braking_hard else 0.0
	_brake_dive = lerpf(_brake_dive, target_dive, 1.0 - exp(-12.0 * delta))

	var pitch_k: float = 13.0 if grounded_rays else 6.5
	terrain_pitch = lerpf(terrain_pitch, target_pitch, 1.0 - exp(-pitch_k * delta))
	visual_pitch = clampf(terrain_pitch + _brake_dive, -MAX_PITCH_RAD, MAX_PITCH_RAD)
	visual_ground_y = lerpf(visual_ground_y, target_ground_off, 1.0 - exp(-15.0 * delta))

	# 2) Inclinação lateral (lean nas curvas ou pezinho estacionado)
	var target_lean: float = 0.0
	if parked_kickstand:
		target_lean = KICKSTAND_LEAN_RAD
	elif bike.rider != null:
		var speed_ratio: float = clampf(absf(bike.forward_speed) / maxf(bike.vehicle_data.max_speed_mps, 1.0), 0.0, 1.0)
		var dir_sign: float = -1.0 if bike.forward_speed < -0.15 else 1.0
		var air_damp: float = 1.0 if (on_floor or grounded_rays) else 0.45
		target_lean = clampf(steer * speed_ratio * dir_sign * 0.25 * air_damp, -0.27, 0.27)
	visual_lean = lerpf(visual_lean, target_lean, 1.0 - exp(-8.5 * delta))

	bike.bike_pivot.position = Vector3(0.0, visual_ground_y + visual_step_offset_y - landing_squat, 0.0)
	bike.bike_pivot.rotation = Vector3(visual_pitch, 0.0, visual_lean)

	_update_sub_pivots(bike, delta, throttle, steer, braking, parked_kickstand)
	_update_dust(bike, on_floor or grounded_rays, is_braking_hard, surface_mask)


func _update_sub_pivots(
	bike: BicycleController, delta: float, throttle: float, steer: float, braking: bool, parked_kickstand: bool
) -> void:
	var target_ks: float = 1.0 if parked_kickstand else 0.0
	kickstand_deploy = lerpf(kickstand_deploy, target_ks, 1.0 - exp(-9.0 * delta))
	if bike.kickstand_pivot != null:
		bike.kickstand_pivot.rotation = Vector3(
			lerpf(deg_to_rad(-82.0), deg_to_rad(-6.0), kickstand_deploy),
			0.0,
			lerpf(0.0, deg_to_rad(-24.0), kickstand_deploy)
		)

	var target_steer: float = steer * deg_to_rad(26.0)
	steer_angle = lerpf(steer_angle, target_steer, 1.0 - exp(-12.0 * delta))
	if bike.fork_pivot != null:
		bike.fork_pivot.rotation = Vector3(0.0, steer_angle, 0.0)

	var dist_step: float = bike.forward_speed * delta
	wheel_angle = wrapf(wheel_angle - dist_step / WHEEL_RADIUS, -TAU, TAU)
	if bike.front_wheel_pivot != null:
		bike.front_wheel_pivot.rotation.x = wheel_angle
	if bike.rear_wheel_pivot != null:
		bike.rear_wheel_pivot.rotation.x = wheel_angle

	# Pedivela suaviza pedal_effort e retorna para posição neutra horizontal (±PI/2) no coasting
	var actively_pedaling: bool = bike.rider != null and throttle > 0.05 and bike.forward_speed > 0.15 and not braking
	var target_effort: float = clampf(throttle, 0.0, 1.0) if actively_pedaling else 0.0
	pedal_effort = lerpf(pedal_effort, target_effort, 1.0 - exp(-6.5 * delta))
	if actively_pedaling:
		var crank_rate: float = (bike.forward_speed / WHEEL_RADIUS) * 0.62
		crank_angle = wrapf(crank_angle - crank_rate * delta, -PI, PI)
	else:
		var pos_err: float = absf(angle_difference(crank_angle, PI * 0.5))
		var neg_err: float = absf(angle_difference(crank_angle, -PI * 0.5))
		var neutral_crank: float = (PI * 0.5) if pos_err <= neg_err else (-PI * 0.5)
		crank_angle = wrapf(lerp_angle(crank_angle, neutral_crank, 1.0 - exp(-5.2 * delta)), -PI, PI)

	if bike.crank_pivot != null:
		bike.crank_pivot.rotation.x = crank_angle
	if bike.left_pedal_pivot != null:
		bike.left_pedal_pivot.rotation.x = -crank_angle
	if bike.right_pedal_pivot != null:
		bike.right_pedal_pivot.rotation.x = -crank_angle


func _update_dust(
	bike: BicycleController, grounded: bool, is_braking_hard: bool, surface_mask: SurfaceMask
) -> void:
	var is_dry: bool = true
	if bike.rider is PlayerController:
		is_dry = not (bike.rider as PlayerController).is_raining

	var surf: int = SurfaceMask.SurfaceType.NATURAL_GRASS
	var is_dust_surf: bool = false
	if surface_mask != null:
		surf = surface_mask.get_surface_at(bike.global_position.x, bike.global_position.z)
		if surf == SurfaceMask.SurfaceType.DIRT_ROAD or surf == SurfaceMask.SurfaceType.SAND_BANK:
			is_dust_surf = bike.global_position.y >= ValleyLayout.WATER_Y + 0.15

	var moving_dust: bool = absf(bike.forward_speed) > 4.2 or (is_braking_hard and absf(bike.forward_speed) > 2.0)
	dust_active = bike.rider != null and grounded and is_dry and is_dust_surf and moving_dust

	if dust_particles == null:
		return
	if dust_active and surf != _dust_surface and _dust_mat != null:
		_dust_surface = surf
		_dust_mat.albedo_color = (
			Color(0.84, 0.78, 0.62, 0.46)
			if surf == SurfaceMask.SurfaceType.SAND_BANK
			else Color(0.68, 0.56, 0.42, 0.42)
		)
	dust_particles.emitting = dust_active and DisplayServer.get_name() != "headless"
