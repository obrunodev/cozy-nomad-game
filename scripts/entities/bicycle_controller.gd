class_name BicycleController
extends CharacterBody3D
## Controlador da Bicicleta Nômade (Fase 0 / Tier 0): suave, estável, com inércia e inclinação visual nas curvas.

const GRAVITY: float = 22.0
const REVERSE_SPEED_FACTOR: float = 0.32
const COAST_DECEL: float = 4.2

@export var vehicle_data: VehicleData = null

var rider: Node = null
var forward_speed: float = 0.0
var _visual_lean: float = 0.0

@onready var visual_root: Node3D = %VisualRoot


func _ready() -> void:
	if vehicle_data == null:
		vehicle_data = VehicleData.create_bicycle_default()
	add_to_group(&"interactables")
	collision_layer = PhysicsLayers.VEHICLES
	collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.TERRAIN | PhysicsLayers.PROPS_LOW
	_ensure_visual()


func set_rider(p_rider: Node) -> void:
	rider = p_rider
	if rider == null:
		_visual_lean = 0.0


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


func _physics_process(delta: float) -> void:
	if rider != null:
		return
	# Sem piloto: freia suavemente e permanece apoiada no solo
	forward_speed = move_toward(forward_speed, 0.0, vehicle_data.brake_deceleration * delta)
	var forward: Vector3 = -global_transform.basis.z
	velocity.x = forward.x * forward_speed
	velocity.z = forward.z * forward_speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	move_and_slide()
	if visual_root != null:
		_visual_lean = lerpf(_visual_lean, 0.0, clampf(delta * 8.0, 0.0, 1.0))
		visual_root.rotation.z = _visual_lean


## Passo de direção chamado pelo PlayerController quando em PlayerState.RIDING_BIKE.
func drive_step(
	throttle: float,
	steer: float,
	braking: bool,
	delta: float,
	surface_mask: SurfaceMask,
	stamina_mult: float = 1.0
) -> void:
	var surface_mult: float = _surface_speed_multiplier(surface_mask)
	var max_spd: float = vehicle_data.max_speed_mps * surface_mult * stamina_mult

	if braking:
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

	var forward: Vector3 = -global_transform.basis.z
	velocity.x = forward.x * forward_speed
	velocity.z = forward.z * forward_speed
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	move_and_slide()

	# Atualiza velocidade real caso tenha colidido de frente contra parede/árvore
	var actual_forward_spd: float = Vector3(velocity.x, 0.0, velocity.z).dot(forward)
	if absf(actual_forward_spd) < absf(forward_speed) * 0.5 and get_slide_collision_count() > 0:
		forward_speed = actual_forward_spd

	if visual_root != null:
		var speed_ratio: float = clampf(absf(forward_speed) / maxf(vehicle_data.max_speed_mps, 1.0), 0.0, 1.0)
		var target_lean: float = clampf(steer * speed_ratio * 0.24, -0.26, 0.26)
		_visual_lean = lerpf(_visual_lean, target_lean, clampf(delta * 7.5, 0.0, 1.0))
		visual_root.rotation.z = _visual_lean


func _surface_speed_multiplier(mask: SurfaceMask) -> float:
	if mask == null:
		return 1.0
	var surf: int = mask.get_surface_at(global_position.x, global_position.z)
	# Sobre o tabuleiro da ponte (acima do rio), trata como pista firme (100%)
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


func _ensure_visual() -> void:
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "BicycleMesh"
		mi.mesh = EntityMeshes.get_bicycle_mesh()
		visual_root.add_child(mi)
