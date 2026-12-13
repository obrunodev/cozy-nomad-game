class_name VehicleController
extends RigidBody3D
## Custom Raycast Vehicle (RigidBody3D + 4 RayCast3D) calibrado para Jolt Physics.
## Suporta aderência por SurfaceMask, freio de mão real em ladeira (freeze = true) e modos DRIVING <-> PARKED_CAMP.

enum VehicleMode {
	DRIVING = 0,
	PARKED_CAMP = 1,
}

signal sleep_requested(vehicle: VehicleController, actor: Node)

const SUSPENSION_REST_LEN: float = 0.62
const SUSPENSION_STIFFNESS: float = 26000.0
const SUSPENSION_DAMPING: float = 3400.0
const MAX_SUSPENSION_FORCE: float = 18000.0
const ENGINE_FORCE: float = 15200.0
const BRAKE_FORCE: float = 16500.0
const LATERAL_GRIP: float = 9.5
const STEER_TORQUE_RATE: float = 1.95
const REVERSE_MAX_SPEED: float = 7.0

@export var vehicle_data: VehicleData = null

var mode: VehicleMode = VehicleMode.PARKED_CAMP
var driver: Node = null
var fuel: FuelComponent = FuelComponent.new()
var handbrake_engaged: bool = true

var _wheel_rays: Array[RayCast3D] = []
var _last_throttle: float = 0.0
var _last_steer: float = 0.0
var _last_brake: bool = false
var _surface_mask: SurfaceMask = null
var _prev_pos: Vector3 = Vector3.ZERO
var _has_prev_pos: bool = false

@onready var visual_root: Node3D = %VisualRoot
@onready var seat_anchor: Marker3D = %SeatAnchor
@onready var inside_anchor: Marker3D = %InsideAnchor
@onready var exit_anchor: Marker3D = %ExitAnchor
@onready var headlight_left: SpotLight3D = %HeadlightLeft
@onready var headlight_right: SpotLight3D = %HeadlightRight


func _ready() -> void:
	if vehicle_data == null:
		vehicle_data = VehicleData.create_old_car_default()
	fuel.setup(vehicle_data.fuel_capacity, vehicle_data.fuel_consumption_per_km)

	add_to_group(&"interactables")
	collision_layer = PhysicsLayers.VEHICLES
	collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.TERRAIN | PhysicsLayers.PROPS_LOW
	mass = 1150.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0.0, 0.28, 0.0)
	linear_damp = 0.22
	angular_damp = 3.2
	freeze_mode = RigidBody3D.FREEZE_MODE_KINEMATIC

	_ensure_visual()
	_setup_wheel_raycasts()
	set_vehicle_mode(VehicleMode.PARKED_CAMP)


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 1.0, 0.0)


func get_interaction_prompt() -> String:
	return "[E] Dirigir %s (Combustível: %.0f%%)" % [vehicle_data.display_name, fuel.ratio() * 100.0]


func can_interact(_actor: Node) -> bool:
	return driver == null


func interact(actor: Node) -> void:
	if driver != null:
		return
	if actor is PlayerController:
		(actor as PlayerController).mount_vehicle(self)


func request_sleep_inside(actor: Node) -> void:
	if driver != null:
		return
	set_vehicle_mode(VehicleMode.PARKED_CAMP)
	sleep_requested.emit(self, actor)


func set_driver(p_driver: Node) -> void:
	driver = p_driver
	if driver != null:
		handbrake_engaged = false
		set_vehicle_mode(VehicleMode.DRIVING)
	else:
		_last_throttle = 0.0
		_last_steer = 0.0
		_last_brake = true
		handbrake_engaged = true
		set_vehicle_mode(VehicleMode.PARKED_CAMP)


func set_vehicle_mode(next_mode: VehicleMode) -> void:
	mode = next_mode
	if mode == VehicleMode.PARKED_CAMP:
		linear_velocity = Vector3.ZERO
		angular_velocity = Vector3.ZERO
		freeze = true
		handbrake_engaged = true
		set_headlights_enabled(false)
	else:
		freeze = false
		handbrake_engaged = false
		set_headlights_enabled(true)
	reset_physics_interpolation()


func set_headlights_enabled(enabled: bool) -> void:
	if headlight_left != null:
		headlight_left.visible = enabled
	if headlight_right != null:
		headlight_right.visible = enabled


func teleport_vehicle(world_pos: Vector3, yaw_rad: float) -> void:
	var was_frozen: bool = freeze
	freeze = true
	global_position = world_pos
	global_rotation = Vector3(0.0, yaw_rad, 0.0)
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	_prev_pos = world_pos
	_has_prev_pos = true
	freeze = was_frozen
	reset_physics_interpolation()


## Chamado pelo PlayerController em PlayerState.DRIVING_VEHICLE.
func drive_step(
	throttle: float,
	steer: float,
	braking: bool,
	_delta: float,
	surface_mask: SurfaceMask
) -> void:
	_last_throttle = clampf(throttle, -1.0, 1.0)
	_last_steer = clampf(steer, -1.0, 1.0)
	_last_brake = braking
	_surface_mask = surface_mask
	if mode != VehicleMode.DRIVING:
		set_vehicle_mode(VehicleMode.DRIVING)


func _physics_process(delta: float) -> void:
	if freeze:
		return

	# Rastreamento de consumo de combustível por distância real percorrida
	if _has_prev_pos:
		var moved: float = global_position.distance_to(_prev_pos)
		if moved > 0.001 and moved < 25.0 and driver != null:
			fuel.consume_distance_meters(moved)
	_prev_pos = global_position
	_has_prev_pos = true

	var grip: float = _surface_grip_multiplier()
	var grounded_wheels: int = 0
	var up_dir: Vector3 = global_transform.basis.y
	var fwd_dir: Vector3 = -global_transform.basis.z
	var right_dir: Vector3 = global_transform.basis.x
	var fwd_speed: float = linear_velocity.dot(fwd_dir)
	var lat_speed: float = linear_velocity.dot(right_dir)

	# 1) Suspensão por 4 RayCast3D: F = k*x - c*v aplicada no ponto de cada roda
	for ray: RayCast3D in _wheel_rays:
		ray.force_raycast_update()
		if not ray.is_colliding():
			continue
		grounded_wheels += 1
		var hit_point: Vector3 = ray.get_collision_point()
		var ray_origin: Vector3 = ray.global_position
		var hit_dist: float = ray_origin.distance_to(hit_point)
		var compression: float = clampf(SUSPENSION_REST_LEN - hit_dist, 0.0, SUSPENSION_REST_LEN)

		var rel_pos: Vector3 = ray_origin - global_position
		var wheel_vel: Vector3 = linear_velocity + angular_velocity.cross(rel_pos)
		var vel_up: float = wheel_vel.dot(up_dir)
		var spring_f: float = clampf(
			compression * SUSPENSION_STIFFNESS - vel_up * SUSPENSION_DAMPING,
			0.0,
			MAX_SUSPENSION_FORCE
		)
		apply_force(up_dir * spring_f, rel_pos)

	if grounded_wheels == 0:
		return

	var ground_factor: float = float(grounded_wheels) / 4.0

	# 2) Estabilização anti-capotamento suave (mantém o carro estável em terrenos irregulares e colisões)
	var tilt_axis: Vector3 = up_dir.cross(Vector3.UP)
	apply_torque(tilt_axis * 5200.0 * ground_factor)

	# 3) Aderência lateral baseada na SurfaceMask (evita deslize de sabonete)
	var lat_force: Vector3 = -right_dir * lat_speed * mass * LATERAL_GRIP * grip * ground_factor
	apply_central_force(lat_force)

	# 4) Tração longitudinal, velocidade máxima e frenagem
	var max_spd: float = vehicle_data.max_speed_mps * lerpf(0.76, 1.0, grip)
	var has_fuel: bool = not fuel.is_empty()

	if _last_brake or handbrake_engaged:
		var brake_dir: float = -signf(fwd_speed) if absf(fwd_speed) > 0.1 else 0.0
		apply_central_force(fwd_dir * brake_dir * BRAKE_FORCE * grip * ground_factor)
		if absf(fwd_speed) < 0.35 and handbrake_engaged:
			set_vehicle_mode(VehicleMode.PARKED_CAMP)
			return
	elif has_fuel and _last_throttle > 0.05:
		if fwd_speed < max_spd:
			var speed_taper: float = clampf(1.0 - (fwd_speed / max_spd) * 0.65, 0.25, 1.0)
			apply_central_force(fwd_dir * _last_throttle * ENGINE_FORCE * speed_taper * grip * ground_factor)
	elif has_fuel and _last_throttle < -0.05:
		if fwd_speed > -REVERSE_MAX_SPEED:
			apply_central_force(fwd_dir * _last_throttle * ENGINE_FORCE * 0.68 * grip * ground_factor)
	else:
		# Arrasto de rolagem suave
		apply_central_force(-fwd_dir * fwd_speed * mass * 0.9 * ground_factor)

	# 5) Esterçamento estável proporcional à velocidade
	if absf(_last_steer) > 0.02 and absf(fwd_speed) > 0.25:
		var dir_sign: float = -1.0 if fwd_speed < -0.1 else 1.0
		var speed_fac: float = clampf(absf(fwd_speed) / 4.5, 0.25, 1.0)
		var target_yaw_vel: float = _last_steer * STEER_TORQUE_RATE * speed_fac * dir_sign * grip
		angular_velocity.y = lerpf(angular_velocity.y, target_yaw_vel, clampf(delta * 7.5, 0.0, 1.0))


func _surface_grip_multiplier() -> float:
	if _surface_mask == null:
		return 1.0
	var surf: int = _surface_mask.get_surface_at(global_position.x, global_position.z)
	if surf == SurfaceMask.SurfaceType.WATER and global_position.y >= ValleyLayout.WATER_Y + 1.5:
		return 1.0
	match surf:
		SurfaceMask.SurfaceType.ASPHALT, SurfaceMask.SurfaceType.CAMP_PAD_OR_BUILDING:
			return 1.0
		SurfaceMask.SurfaceType.DIRT_ROAD:
			return 0.88
		SurfaceMask.SurfaceType.SAND_BANK:
			return 0.72
		_:
			return 0.78


func _setup_wheel_raycasts() -> void:
	_wheel_rays.clear()
	var offsets: Array[Vector3] = [
		Vector3(-0.78, 0.56, -1.26),
		Vector3(0.78, 0.56, -1.26),
		Vector3(-0.78, 0.56, 1.26),
		Vector3(0.78, 0.56, 1.26),
	]
	for idx: int in offsets.size():
		var ray := RayCast3D.new()
		ray.name = "WheelRay_%d" % idx
		ray.position = offsets[idx]
		ray.target_position = Vector3(0.0, -(SUSPENSION_REST_LEN + 0.12), 0.0)
		ray.collision_mask = PhysicsLayers.SOLID_WORLD
		ray.exclude_parent = true
		ray.enabled = true
		add_child(ray)
		_wheel_rays.append(ray)


func _ensure_visual() -> void:
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "OldCarMesh"
		mi.mesh = EntityMeshes.get_old_car_mesh()
		visual_root.add_child(mi)
