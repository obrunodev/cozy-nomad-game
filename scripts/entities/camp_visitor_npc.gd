class_name CampVisitorNPC
extends CharacterBody3D
## Campista visitante autônomo sobre PlayerAvatarRig com rotina em 3 períodos,
## bancos da Fogueira Coletiva, reação de aceno à campainha da bike e diálogo contextual.

signal dialogue_requested(npc: CampVisitorNPC, actor: Node)

const WALK_SPEED: float = 1.95
const GRAVITY: float = 20.0
const BELL_REACT_RADIUS: float = 14.0

var visitor_id: StringName = &""
var display_name: String = "Visitante"
var lot_id: StringName = &""
var lot_label: String = ""
var afternoon_poi: StringName = &"ponte_do_riacho"
var bench_slot: int = 0
var morning_spot: StringName = &"lot"
var prop_kind: StringName = &"none"
var hat_style: StringName = &""
var hat_color: Color = Color.WHITE
var has_backpack: bool = false
var has_pending_request: bool = false

var is_sitting_bench: bool = false
var is_warming_hands: bool = false
var holding_guitar: bool = false
var is_sleeping_in_tent: bool = false
var occupied_spot: RelaxSpot = null
var bell_wave_count: int = 0

var visual_root: Node3D = null
var avatar_rig: PlayerAvatarRig = null
var _prop_mesh: MeshInstance3D = null
var _speech_label: Label3D = null

var _terrain: TerrainGenerator = null
var _layout: ValleyLayout = null
var _waypoint_queue: Array[Vector2] = []
var _face_after_arrival_xz: Vector2 = Vector2.ZERO
var _has_face_after_arrival: bool = false
var _pending_bench: RelaxSpot = null

var _wave_timer: float = 0.0
var _speech_timer: float = 0.0
var _anim_time: float = 0.0
var _stuck_timer: float = 0.0
var _last_progress_pos: Vector2 = Vector2.ZERO
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _ready() -> void:
	add_to_group(&"interactables")
	collision_layer = PhysicsLayers.ACTORS
	collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.TERRAIN
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.25


func _exit_tree() -> void:
	leave_bench(false)


func setup(
	profile: Dictionary,
	assignment: Dictionary,
	p_lot_label: String,
	terrain: TerrainGenerator,
	layout: ValleyLayout
) -> void:
	visitor_id = assignment.get("visitor_id", &"visitor") as StringName
	display_name = String(profile.get("name", "Visitante"))
	lot_id = assignment.get("lot_id", &"lote_01") as StringName
	lot_label = p_lot_label
	afternoon_poi = assignment.get("afternoon_poi", &"ponte_do_riacho") as StringName
	bench_slot = int(assignment.get("bench_slot", 0))
	morning_spot = assignment.get("morning_spot", &"lot") as StringName
	prop_kind = profile.get("prop_kind", &"none") as StringName
	hat_style = profile.get("hat_style", &"") as StringName
	hat_color = profile.get("hat_color", Color.WHITE) as Color
	has_backpack = bool(profile.get("has_backpack", false))
	_terrain = terrain
	_layout = layout
	_rng.seed = visitor_id.hash() + 1600
	_build_body_and_rig(VisitorSchedule.build_appearance(profile))


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 1.10, 0.0)


func get_interaction_prompt() -> String:
	if has_pending_request:
		return "[E] Conversar com %s (★ Pedido do dia!)" % display_name
	return "[E] Conversar com %s" % display_name


func can_interact(_actor: Node) -> bool:
	return not is_sleeping_in_tent


func interact(actor: Node) -> void:
	if is_sleeping_in_tent:
		return
	if actor is Node3D:
		_face_world_pos((actor as Node3D).global_position)
	dialogue_requested.emit(self, actor)


func set_destination_xz(
	target_xz: Vector2,
	waypoints: VisitorWaypoints,
	face_target_xz: Vector2 = Vector2.ZERO,
	target_bench: RelaxSpot = null
) -> void:
	if is_sleeping_in_tent:
		set_sleeping_in_tent(false)
	if is_sitting_bench and target_bench != occupied_spot:
		leave_bench(true)

	_pending_bench = target_bench
	_has_face_after_arrival = face_target_xz != Vector2.ZERO
	_face_after_arrival_xz = face_target_xz

	var cur_xz := Vector2(global_position.x, global_position.z)
	if waypoints != null:
		_waypoint_queue = waypoints.find_path(cur_xz, target_xz)
	else:
		_waypoint_queue = [target_xz]
	_stuck_timer = 0.0
	_last_progress_pos = cur_xz


func snap_to_xz(target_xz: Vector2, face_target_xz: Vector2 = Vector2.ZERO) -> void:
	leave_bench(false)
	_waypoint_queue.clear()
	_pending_bench = null
	var sy: float = _ground_height_at(target_xz.x, target_xz.y)
	global_position = Vector3(target_xz.x, sy + 0.04, target_xz.y)
	velocity = Vector3.ZERO
	if face_target_xz != Vector2.ZERO:
		var dir: Vector2 = face_target_xz - target_xz
		if dir.length_squared() > 0.01:
			rotation.y = atan2(-dir.x, -dir.y)
	reset_physics_interpolation()


func sit_on_bench(spot: RelaxSpot) -> bool:
	if spot == null or not is_instance_valid(spot):
		return false
	if spot.occupant != null and spot.occupant != self:
		return false
	if is_sleeping_in_tent:
		set_sleeping_in_tent(false)
	leave_bench(false)
	_waypoint_queue.clear()
	_pending_bench = null
	occupied_spot = spot
	spot.set_occupant(self)
	is_sitting_bench = true
	is_warming_hands = false
	collision_mask = 0
	velocity = Vector3.ZERO
	global_position = spot.get_seat_world_position()
	rotation.y = spot.get_seat_world_yaw()
	reset_physics_interpolation()
	return true


func leave_bench(teleport_exit: bool = true) -> void:
	if occupied_spot != null and is_instance_valid(occupied_spot):
		var spot: RelaxSpot = occupied_spot
		if spot.occupant == self:
			spot.set_occupant(null)
		if teleport_exit and is_inside_tree():
			global_position = spot.get_safe_exit_position(get_world_3d())
			rotation.y = spot.get_seat_world_yaw()
			reset_physics_interpolation()
	occupied_spot = null
	is_sitting_bench = false
	collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.TERRAIN


func set_sleeping_in_tent(sleeping: bool) -> void:
	if sleeping:
		leave_bench(false)
		_waypoint_queue.clear()
		_pending_bench = null
		is_warming_hands = false
		holding_guitar = false
		is_sleeping_in_tent = true
		collision_layer = 0
		collision_mask = 0
		if visual_root != null:
			visual_root.visible = false
		if _speech_label != null:
			_speech_label.visible = false
	else:
		is_sleeping_in_tent = false
		collision_layer = PhysicsLayers.ACTORS
		collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.TERRAIN
		if visual_root != null:
			visual_root.visible = true


func react_to_bike_bell(bell_world_pos: Vector3) -> bool:
	if is_sleeping_in_tent:
		return false
	if global_position.distance_to(bell_world_pos) > BELL_REACT_RADIUS:
		return false
	if not is_sitting_bench:
		_face_world_pos(bell_world_pos)
	_wave_timer = 2.6
	_speech_timer = 2.6
	bell_wave_count += 1
	if _speech_label != null:
		_speech_label.text = _pick_bell_greeting()
		_speech_label.visible = true
	return true


func show_speech_bubble(text: String, duration: float = 2.5) -> void:
	if _speech_label == null or is_sleeping_in_tent:
		return
	_speech_label.text = text
	_speech_label.visible = true
	_speech_timer = maxf(_speech_timer, duration)


func is_waving() -> bool:
	return _wave_timer > 0.0


func _physics_process(delta: float) -> void:
	_anim_time += delta
	if _wave_timer > 0.0:
		_wave_timer = maxf(0.0, _wave_timer - delta)
	if _speech_timer > 0.0:
		_speech_timer = maxf(0.0, _speech_timer - delta)
		if _speech_timer <= 0.0 and _speech_label != null:
			_speech_label.visible = false

	if is_sleeping_in_tent:
		return

	if is_sitting_bench:
		if occupied_spot == null or not is_instance_valid(occupied_spot):
			leave_bench(false)
		else:
			global_position = occupied_spot.get_seat_world_position()
			rotation.y = occupied_spot.get_seat_world_yaw()
			VisitorPoseHelper.update_npc_pose(
				avatar_rig, delta, 0.0, true, false, holding_guitar, _wave_timer, _anim_time, _prop_mesh, prop_kind
			)
			return

	var horiz_speed: float = 0.0
	if not _waypoint_queue.is_empty():
		var target_xz: Vector2 = _waypoint_queue[0]
		var cur_xz := Vector2(global_position.x, global_position.z)
		var diff: Vector2 = target_xz - cur_xz
		var dist: float = diff.length()
		if dist <= 0.48:
			_waypoint_queue.pop_front()
			_stuck_timer = 0.0
			if _waypoint_queue.is_empty():
				_on_arrived_destination()
		else:
			var dir2: Vector2 = diff / dist
			var next_xz: Vector2 = cur_xz + dir2 * WALK_SPEED * delta
			if _is_water_hazard(next_xz.x, next_xz.y):
				_waypoint_queue.clear()
				velocity.x = 0.0
				velocity.z = 0.0
			else:
				velocity.x = dir2.x * WALK_SPEED
				velocity.z = dir2.y * WALK_SPEED
				horiz_speed = WALK_SPEED
				var target_yaw: float = atan2(-dir2.x, -dir2.y)
				rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-9.0 * delta))

			if cur_xz.distance_to(_last_progress_pos) < 0.06 * delta:
				_stuck_timer += delta
				if _stuck_timer >= 2.2:
					# Avança com segurança para o próximo waypoint se um obstáculo travar a rota
					var safe_pt: Vector2 = _waypoint_queue.pop_front() as Vector2
					_stuck_timer = 0.0
					if not _is_water_hazard(safe_pt.x, safe_pt.y):
						global_position = Vector3(safe_pt.x, _ground_height_at(safe_pt.x, safe_pt.y) + 0.04, safe_pt.y)
						reset_physics_interpolation()
					if _waypoint_queue.is_empty():
						_on_arrived_destination()
			else:
				_stuck_timer = 0.0
				_last_progress_pos = cur_xz
	else:
		velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
		velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	move_and_slide()

	# Garante que escorregões de colisão nunca empurrem o NPC para dentro do riacho/poço
	if _is_water_hazard(global_position.x, global_position.z):
		var safe_y: float = _ground_height_at(global_position.x, global_position.z)
		global_position.y = maxf(global_position.y, safe_y + 0.05)

	VisitorPoseHelper.update_npc_pose(
		avatar_rig, delta, horiz_speed, false, is_warming_hands, holding_guitar, _wave_timer, _anim_time, _prop_mesh, prop_kind
	)


func _on_arrived_destination() -> void:
	velocity.x = 0.0
	velocity.z = 0.0
	if _pending_bench != null and is_instance_valid(_pending_bench) and _pending_bench.occupant == null:
		sit_on_bench(_pending_bench)
		return
	if _has_face_after_arrival:
		var cur_xz := Vector2(global_position.x, global_position.z)
		var dir: Vector2 = _face_after_arrival_xz - cur_xz
		if dir.length_squared() > 0.01:
			rotation.y = atan2(-dir.x, -dir.y)


func _face_world_pos(wpos: Vector3) -> void:
	var dx: float = wpos.x - global_position.x
	var dz: float = wpos.z - global_position.z
	if dx * dx + dz * dz > 0.01:
		rotation.y = atan2(-dx, -dz)


func _is_water_hazard(x: float, z: float) -> bool:
	if _layout == null:
		return false
	if _layout.is_under_bridge_span(x, z, -1.5, 2.5):
		return false
	return _layout.water_distance(x, z) < 0.25


func _ground_height_at(x: float, z: float) -> float:
	if _layout != null and _layout.is_under_bridge_span(x, z, -1.5, 2.5):
		return ValleyLayout.BRIDGE_DECK_Y
	if _terrain != null:
		return _terrain.height_at(x, z)
	return ValleyLayout.VILLAGE_Y


func _pick_bell_greeting() -> String:
	match visitor_id:
		&"gui":
			return ["Show de bike!", "Bom pedal!", "Opa!!"][_rng.randi() % 3]
		&"leo":
			return ["Opa! Bom som!", "Salve!", "Bom pedal!"][_rng.randi() % 3]
		&"bia":
			return ["Opa! Belo passeio!", "Oi! Tudo ótimo?", "Bom pedal!"][_rng.randi() % 3]
		&"marta":
			return ["Oi, querido(a)!", "Bom passeio!", "Opa!"][_rng.randi() % 3]
		_:
			return ["Opa! Tudo bão?", "Bom pedal!", "Salve!"][_rng.randi() % 3]


func _build_body_and_rig(appearance: AvatarAppearanceData) -> void:
	var col := CollisionShape3D.new()
	col.name = "BodyCollision"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.32
	cap.height = 1.72
	col.shape = cap
	col.position = Vector3(0.0, 0.86, 0.0)
	add_child(col)

	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	var bp_slot: Node3D = null
	if has_backpack:
		bp_slot = Node3D.new()
		bp_slot.name = "BackpackSlot"
		visual_root.add_child(bp_slot)

	avatar_rig = PlayerAvatarRig.new()
	avatar_rig.name = "AvatarRig"
	visual_root.add_child(avatar_rig)
	avatar_rig.setup(bp_slot, appearance)
	_prop_mesh = VisitorPoseHelper.prepare_npc_rig(avatar_rig, hat_style, hat_color, prop_kind)

	_speech_label = Label3D.new()
	_speech_label.name = "SpeechBubble"
	_speech_label.position = Vector3(0.0, 2.16, 0.0)
	_speech_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_speech_label.pixel_size = 0.0052
	_speech_label.font_size = 44
	_speech_label.outline_size = 12
	_speech_label.modulate = Color(1.0, 0.96, 0.78)
	_speech_label.outline_modulate = Color(0.10, 0.07, 0.05)
	_speech_label.visible = false
	add_child(_speech_label)
