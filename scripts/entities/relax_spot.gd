class_name RelaxSpot
extends Node3D
## Ponto interativo reutilizável para bancos, redes e futuras cadeiras portáteis (#17) ou visitantes (#16).

signal relax_requested(spot: RelaxSpot, actor: Node)

@export var spot_kind: StringName = &"bench"
@export var prompt_text: String = "[E] Sentar"
@export var comfort_rate: float = 7.5
@export var sway_amplitude: float = 0.0
@export var warmth_bonus: bool = false
@export var interact_offset: Vector3 = Vector3(0.0, 0.55, 0.0)

var occupant: Node = null
var seat_anchor: Marker3D = null
var exit_anchor: Marker3D = null
var sway_target: Node3D = null
var solid_body: StaticBody3D = null

var _sway_phase: float = 0.0
var _current_sway: float = 0.0


func _ready() -> void:
	add_to_group(&"interactables")
	if seat_anchor == null:
		seat_anchor = get_node_or_null("SeatAnchor") as Marker3D
	if exit_anchor == null:
		exit_anchor = get_node_or_null("ExitAnchor") as Marker3D
	if seat_anchor == null:
		seat_anchor = Marker3D.new()
		seat_anchor.name = "SeatAnchor"
		add_child(seat_anchor)
	if exit_anchor == null:
		exit_anchor = Marker3D.new()
		exit_anchor.name = "ExitAnchor"
		exit_anchor.position = Vector3(0.0, 0.05, -0.85)
		add_child(exit_anchor)


func configure(
	p_kind: StringName,
	p_prompt: String,
	p_comfort_rate: float,
	p_sway_amp: float = 0.0,
	p_warmth: bool = false,
	p_seat_local: Vector3 = Vector3(0.0, 0.48, 0.0),
	p_seat_yaw: float = 0.0,
	p_exit_local: Vector3 = Vector3(0.0, 0.05, -0.85)
) -> void:
	spot_kind = p_kind
	prompt_text = p_prompt
	comfort_rate = p_comfort_rate
	sway_amplitude = p_sway_amp
	warmth_bonus = p_warmth

	if seat_anchor == null:
		seat_anchor = Marker3D.new()
		seat_anchor.name = "SeatAnchor"
		add_child(seat_anchor)
	seat_anchor.position = p_seat_local
	seat_anchor.rotation = Vector3(0.0, p_seat_yaw, 0.0)

	if exit_anchor == null:
		exit_anchor = Marker3D.new()
		exit_anchor.name = "ExitAnchor"
		add_child(exit_anchor)
	exit_anchor.position = p_exit_local


func _process(delta: float) -> void:
	if sway_amplitude <= 0.0005:
		return
	if occupant != null and is_instance_valid(occupant):
		_sway_phase += delta * 1.45
		var target_sway: float = sin(_sway_phase) * sway_amplitude
		_current_sway = lerpf(_current_sway, target_sway, clampf(delta * 4.0, 0.0, 1.0))
	else:
		_current_sway = lerpf(_current_sway, 0.0, clampf(delta * 3.0, 0.0, 1.0))
	if sway_target != null and is_instance_valid(sway_target):
		sway_target.rotation.x = _current_sway


func get_interaction_position() -> Vector3:
	return to_global(interact_offset)


func get_interaction_prompt() -> String:
	return prompt_text


func can_interact(actor: Node) -> bool:
	return actor != null and (occupant == null or not is_instance_valid(occupant))


func interact(actor: Node) -> void:
	if not can_interact(actor):
		return
	relax_requested.emit(self, actor)
	if actor.has_method(&"sit_in_relax_spot"):
		actor.call(&"sit_in_relax_spot", self)


func set_occupant(node: Node) -> void:
	occupant = node
	if node == null:
		_sway_phase = 0.0


func get_current_sway() -> float:
	return _current_sway


func get_seat_world_position() -> Vector3:
	return seat_anchor.global_position if seat_anchor != null else global_position


func get_seat_world_yaw() -> float:
	return seat_anchor.global_rotation.y if seat_anchor != null else global_rotation.y


func get_collision_rids() -> Array[RID]:
	var out: Array[RID] = []
	if solid_body != null and is_instance_valid(solid_body):
		out.append(solid_body.get_rid())
	return out


## Retorna a posição segura de ExitAnchor validada acima do terreno/deck e livre de colisões sólidas.
func get_safe_exit_position(world_3d: World3D) -> Vector3:
	var candidates: Array[Vector3] = []
	if exit_anchor != null:
		candidates.append(exit_anchor.global_position)
	candidates.append(to_global(Vector3(0.0, 0.05, -0.92)))
	candidates.append(to_global(Vector3(0.0, 0.05, 0.92)))
	candidates.append(to_global(Vector3(-1.45, 0.05, 0.0)))
	candidates.append(to_global(Vector3(1.45, 0.05, 0.0)))

	if world_3d == null:
		return candidates[0]

	var space: PhysicsDirectSpaceState3D = world_3d.direct_space_state
	var shape := CapsuleShape3D.new()
	shape.radius = 0.32
	shape.height = 1.60
	var exclude_rids: Array[RID] = get_collision_rids()

	for cand: Vector3 in candidates:
		var grounded: Vector3 = _snap_to_floor(space, cand)
		var query := PhysicsShapeQueryParameters3D.new()
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, grounded + Vector3(0.0, 0.92, 0.0))
		query.collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.PROPS_LOW
		query.exclude = exclude_rids
		var hits: Array[Dictionary] = space.intersect_shape(query, 1)
		if hits.is_empty():
			return grounded

	return _snap_to_floor(space, candidates[0])


func _snap_to_floor(space: PhysicsDirectSpaceState3D, pos: Vector3) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(
		pos + Vector3(0.0, 1.25, 0.0),
		pos + Vector3(0.0, -2.0, 0.0),
		PhysicsLayers.TERRAIN | PhysicsLayers.WORLD_SOLID
	)
	var hit: Dictionary = space.intersect_ray(q)
	if not hit.is_empty():
		var hit_pos: Vector3 = hit["position"] as Vector3
		return Vector3(pos.x, hit_pos.y + 0.04, pos.z)
	return pos + Vector3(0.0, 0.08, 0.0)
