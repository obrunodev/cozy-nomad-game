class_name CampPet
extends CharacterBody3D
## Mascote do Camping ("Pipoca", o vira-lata caramelo amigável):
## fica na caminha perto da Cantina, aceita carinho (+12 Conforto), ganha petisco para seguir o jogador
## sem travar em árvores ou água e retorna com segurança à Cantina se ficar > 26 m atrás.

signal pet_interaction_requested(pet: CampPet, actor: Node)
signal returned_home_to_cantina()

enum PetState {
	LOUNGE_CANTINA = 0,
	FOLLOW_PLAYER = 1,
	SLEEP_NEAR_CAMP = 2,
	PETTED_HAPPY = 3,
}

const PET_NAME: String = "Pipoca"
const MAX_FOLLOW_DISTANCE: float = 26.0
const FOLLOW_STOP_DIST: float = 2.6
const FOLLOW_RESUME_DIST: float = 3.5
const SLEEP_CAMP_RADIUS: float = 8.0
const GRAVITY: float = 20.0

var state: PetState = PetState.LOUNGE_CANTINA
var is_following_today: bool = false
var home_position: Vector3 = Vector3(-20.2, ValleyLayout.VILLAGE_Y + 0.04, 53.2)
var home_yaw: float = deg_to_rad(-135.0)

var visual_root: Node3D = null
var _body_pivot: Node3D = null
var _head_pivot: Node3D = null
var _ear_l_pivot: Node3D = null
var _ear_r_pivot: Node3D = null
var _tail_pivot: Node3D = null
var _leg_fl: Node3D = null
var _leg_fr: Node3D = null
var _leg_bl: Node3D = null
var _leg_br: Node3D = null
var _heart_mi: MeshInstance3D = null
var _bark_player: AudioStreamPlayer3D = null

var _player: PlayerController = null
var _camp: CampManager = null
var _layout: ValleyLayout = null
var _terrain: TerrainGenerator = null

var _anim_time: float = 0.0
var _gait_phase: float = 0.0
var _happy_timer: float = 0.0
var _state_before_happy: PetState = PetState.LOUNGE_CANTINA
var _stuck_timer: float = 0.0
var _steer_side: float = 1.0


func _ready() -> void:
	add_to_group(&"interactables")
	collision_layer = PhysicsLayers.ACTORS
	collision_mask = PhysicsLayers.WORLD_SOLID | PhysicsLayers.TERRAIN
	floor_max_angle = deg_to_rad(46.0)
	floor_snap_length = 0.25
	_build_visual_rig()


func setup(
	p_home_pos: Vector3,
	p_home_yaw: float,
	player: PlayerController,
	camp: CampManager,
	layout: ValleyLayout,
	terrain: TerrainGenerator
) -> void:
	home_position = p_home_pos
	home_yaw = p_home_yaw
	_player = player
	_camp = camp
	_layout = layout
	_terrain = terrain
	return_to_cantina(false)


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 0.46, 0.0)


func get_interaction_prompt() -> String:
	return "[E] %s (Carinho / Petisco)" % PET_NAME


func can_interact(_actor: Node) -> bool:
	return true


func interact(actor: Node) -> void:
	if actor is Node3D:
		_face_pos((actor as Node3D).global_position)
	pet_interaction_requested.emit(self, actor)


func set_following_mode(following: bool) -> void:
	is_following_today = following
	if following:
		state = PetState.FOLLOW_PLAYER
		_state_before_happy = PetState.FOLLOW_PLAYER
	else:
		return_to_cantina(false)


func trigger_happy_reaction(play_sound: bool = true) -> void:
	if state != PetState.PETTED_HAPPY:
		_state_before_happy = state
	state = PetState.PETTED_HAPPY
	_happy_timer = 2.2
	if _heart_mi != null:
		_heart_mi.visible = true
	if play_sound and _bark_player != null and DisplayServer.get_name() != "headless":
		_bark_player.play()


func return_to_cantina(emit_notice: bool = true) -> void:
	is_following_today = false
	state = PetState.LOUNGE_CANTINA
	_state_before_happy = PetState.LOUNGE_CANTINA
	_happy_timer = 0.0
	if _heart_mi != null:
		_heart_mi.visible = false
	global_position = home_position
	rotation = Vector3(0.0, home_yaw, 0.0)
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	if emit_notice:
		returned_home_to_cantina.emit()


func is_heart_visible() -> bool:
	return _heart_mi != null and _heart_mi.visible


func _physics_process(delta: float) -> void:
	_anim_time += delta
	if _happy_timer > 0.0:
		_happy_timer = maxf(0.0, _happy_timer - delta)
		if _happy_timer <= 0.0:
			if _heart_mi != null:
				_heart_mi.visible = false
			state = PetState.FOLLOW_PLAYER if is_following_today else _state_before_happy

	var move_speed: float = 0.0
	var lying_down: bool = false
	var happy_active: bool = _happy_timer > 0.0

	if happy_active and not is_following_today:
		velocity.x = 0.0
		velocity.z = 0.0
		if _player != null and is_instance_valid(_player):
			_face_pos(_player.global_position)
	elif is_following_today and _player != null and is_instance_valid(_player):
		var dist_p: float = global_position.distance_to(_player.global_position)
		if dist_p > MAX_FOLLOW_DISTANCE:
			return_to_cantina(true)
			_update_procedural_anim(delta, 0.0, false)
			return

		var camp_anchor: Vector3 = _resolve_camp_rest_anchor()
		var player_near_camp: bool = (
			camp_anchor != Vector3.ZERO
			and _player.global_position.distance_to(camp_anchor) <= SLEEP_CAMP_RADIUS
			and Vector2(_player.velocity.x, _player.velocity.z).length() < 0.8
		)
		if player_near_camp and global_position.distance_to(camp_anchor) <= 3.2:
			state = PetState.SLEEP_NEAR_CAMP
			lying_down = true
			velocity.x = 0.0
			velocity.z = 0.0
		else:
			state = PetState.FOLLOW_PLAYER
			var desired_pos: Vector3 = camp_anchor if player_near_camp else _compute_follow_target()
			var to_target := Vector2(desired_pos.x - global_position.x, desired_pos.z - global_position.z)
			var d_target: float = to_target.length()
			var stop_thresh: float = 1.6 if player_near_camp else FOLLOW_STOP_DIST
			if d_target > stop_thresh:
				var dir2: Vector2 = to_target / d_target
				var spd: float = clampf(lerpf(2.8, 6.2, (d_target - stop_thresh) / 6.0), 2.4, 6.2)
				var cand_x: float = global_position.x + dir2.x * spd * delta
				var cand_z: float = global_position.z + dir2.y * spd * delta
				if _is_water_hazard(cand_x, cand_z):
					velocity.x = 0.0
					velocity.z = 0.0
				else:
					var steer_dir: Vector2 = dir2
					if _stuck_timer > 0.35:
						steer_dir = (dir2 + Vector2(-dir2.y, dir2.x) * (_steer_side * 0.85)).normalized()
					velocity.x = steer_dir.x * spd
					velocity.z = steer_dir.y * spd
					move_speed = spd
					var target_yaw: float = atan2(-steer_dir.x, -steer_dir.y)
					rotation.y = lerp_angle(rotation.y, target_yaw, 1.0 - exp(-10.0 * delta))
			else:
				velocity.x = lerpf(velocity.x, 0.0, 1.0 - exp(-10.0 * delta))
				velocity.z = lerpf(velocity.z, 0.0, 1.0 - exp(-10.0 * delta))
				_face_pos(_player.global_position)
	else:
		# LOUNGE_CANTINA: fica relaxado na caminha perto da Recepção/Cantina
		state = PetState.LOUNGE_CANTINA
		velocity.x = 0.0
		velocity.z = 0.0
		var player_close: bool = _player != null and is_instance_valid(_player) and global_position.distance_to(_player.global_position) <= 5.5
		lying_down = not player_close
		if player_close:
			_face_pos(_player.global_position)
		else:
			rotation.y = lerp_angle(rotation.y, home_yaw, 1.0 - exp(-4.0 * delta))

	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = minf(velocity.y, 0.0)

	var prev_xz := Vector2(global_position.x, global_position.z)
	move_and_slide()
	if move_speed > 0.5:
		var moved: float = Vector2(global_position.x, global_position.z).distance_to(prev_xz)
		if moved < 0.25 * move_speed * delta and get_slide_collision_count() > 0:
			_stuck_timer += delta
			if _stuck_timer > 1.3:
				_steer_side *= -1.0
				_stuck_timer = 0.4
		else:
			_stuck_timer = maxf(0.0, _stuck_timer - delta * 2.0)
	else:
		_stuck_timer = 0.0

	if _is_water_hazard(global_position.x, global_position.z) and _terrain != null:
		global_position.y = maxf(global_position.y, _terrain.height_at(global_position.x, global_position.z) + 0.04)

	_update_procedural_anim(delta, move_speed, lying_down)


func _compute_follow_target() -> Vector3:
	if _player == null:
		return home_position
	var fwd: Vector3 = _player.get_aim_forward()
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var right: Vector3 = Vector3(-fwd.z, 0.0, fwd.x)
	return _player.global_position - fwd * 2.2 + right * 0.9


func _resolve_camp_rest_anchor() -> Vector3:
	if _camp == null:
		return Vector3.ZERO
	if _camp.active_tent != null and is_instance_valid(_camp.active_tent):
		var b := Basis(Vector3.UP, _camp.active_tent.global_rotation.y)
		return _camp.active_tent.global_position + b * Vector3(1.55, 0.0, -1.35)
	if _camp.active_stove != null and is_instance_valid(_camp.active_stove):
		return _camp.active_stove.global_position + Vector3(1.4, 0.0, 0.8)
	return Vector3.ZERO


func _is_water_hazard(x: float, z: float) -> bool:
	if _layout == null:
		return false
	if _layout.is_under_bridge_span(x, z, -1.5, 2.5):
		return false
	return _layout.water_distance(x, z) < 0.30


func _face_pos(wpos: Vector3) -> void:
	var dx: float = wpos.x - global_position.x
	var dz: float = wpos.z - global_position.z
	if dx * dx + dz * dz > 0.01:
		rotation.y = lerp_angle(rotation.y, atan2(-dx, -dz), 0.28)


func _update_procedural_anim(delta: float, move_speed: float, lying_down: bool) -> void:
	if visual_root == null or _body_pivot == null:
		return

	var happy: bool = (state == PetState.PETTED_HAPPY) or (_happy_timer > 0.0)
	var wag_speed: float = 19.0 if happy else (10.0 if move_speed > 0.3 or is_following_today else 4.5)
	var wag_amp: float = 0.62 if happy else (0.34 if not lying_down else 0.14)
	if _tail_pivot != null:
		_tail_pivot.rotation = Vector3(0.62, sin(_anim_time * wag_speed) * wag_amp, sin(_anim_time * wag_speed) * 0.16)

	var hop_y: float = 0.0
	if happy and move_speed <= 0.3:
		hop_y = absf(sin(_anim_time * 9.5)) * 0.14
	elif move_speed > 0.3:
		_gait_phase += delta * move_speed * 3.4
		hop_y = absf(sin(_gait_phase)) * 0.045

	var target_root_y: float = -0.11 if lying_down else hop_y
	visual_root.position.y = lerpf(visual_root.position.y, target_root_y, clampf(delta * 14.0, 0.0, 1.0))

	if _head_pivot != null:
		var look_bob: float = sin(_anim_time * 3.2) * 0.05 if not lying_down else 0.03
		_head_pivot.rotation = Vector3(
			(-0.14 if happy else (0.12 if lying_down else look_bob)),
			sin(_anim_time * 1.4) * 0.10 if happy else 0.0,
			0.12 * sin(_anim_time * 5.0) if happy else 0.0
		)
	if _ear_l_pivot != null and _ear_r_pivot != null:
		var ear_bounce: float = hop_y * 1.4 + sin(_anim_time * 6.0) * (0.08 if happy else 0.02)
		_ear_l_pivot.rotation = Vector3(0.0, 0.0, -0.22 - ear_bounce)
		_ear_r_pivot.rotation = Vector3(0.0, 0.0, 0.22 + ear_bounce)

	if lying_down:
		_leg_fl.rotation.x = 1.25
		_leg_fr.rotation.x = 1.25
		_leg_bl.rotation.x = -1.15
		_leg_br.rotation.x = -1.15
	elif move_speed > 0.25:
		var s: float = sin(_gait_phase) * 0.62
		_leg_fl.rotation.x = s
		_leg_br.rotation.x = s
		_leg_fr.rotation.x = -s
		_leg_bl.rotation.x = -s
	else:
		for leg: Node3D in [_leg_fl, _leg_fr, _leg_bl, _leg_br]:
			leg.rotation.x = lerpf(leg.rotation.x, 0.0, clampf(delta * 10.0, 0.0, 1.0))

	if _heart_mi != null and _heart_mi.visible:
		var prog: float = 1.0 - clampf(_happy_timer / 2.2, 0.0, 1.0)
		_heart_mi.position = Vector3(0.0, 0.72 + prog * 0.36 + sin(_anim_time * 6.0) * 0.03, -0.18)
		var sc: float = 0.85 + sin(_anim_time * 8.0) * 0.14
		_heart_mi.scale = Vector3(sc, sc, sc)
		_heart_mi.rotation.y = _anim_time * 2.4


func _build_visual_rig() -> void:
	var col := CollisionShape3D.new()
	col.name = "PetCollision"
	var cap := CapsuleShape3D.new()
	cap.radius = 0.24
	cap.height = 0.60
	col.shape = cap
	col.position = Vector3(0.0, 0.30, 0.0)
	add_child(col)

	visual_root = Node3D.new()
	visual_root.name = "VisualRoot"
	add_child(visual_root)

	_body_pivot = Node3D.new()
	_body_pivot.name = "BodyPivot"
	visual_root.add_child(_body_pivot)

	var body_mi := MeshInstance3D.new()
	body_mi.mesh = VisitorMeshes.get_pet_body_mesh()
	_body_pivot.add_child(body_mi)

	_head_pivot = Node3D.new()
	_head_pivot.name = "HeadPivot"
	_head_pivot.position = Vector3(0.0, 0.41, -0.25)
	_body_pivot.add_child(_head_pivot)
	var head_mi := MeshInstance3D.new()
	head_mi.mesh = VisitorMeshes.get_pet_head_mesh()
	_head_pivot.add_child(head_mi)

	_ear_l_pivot = Node3D.new()
	_ear_l_pivot.position = Vector3(-0.118, 0.15, -0.02)
	_head_pivot.add_child(_ear_l_pivot)
	var ear_l := MeshInstance3D.new()
	ear_l.mesh = VisitorMeshes.get_pet_ear_mesh()
	_ear_l_pivot.add_child(ear_l)

	_ear_r_pivot = Node3D.new()
	_ear_r_pivot.position = Vector3(0.118, 0.15, -0.02)
	_head_pivot.add_child(_ear_r_pivot)
	var ear_r := MeshInstance3D.new()
	ear_r.mesh = VisitorMeshes.get_pet_ear_mesh()
	_ear_r_pivot.add_child(ear_r)

	_tail_pivot = Node3D.new()
	_tail_pivot.name = "TailPivot"
	_tail_pivot.position = Vector3(0.0, 0.37, 0.23)
	_body_pivot.add_child(_tail_pivot)
	var tail_mi := MeshInstance3D.new()
	tail_mi.mesh = VisitorMeshes.get_pet_tail_mesh()
	_tail_pivot.add_child(tail_mi)

	var leg_mesh: ArrayMesh = VisitorMeshes.get_pet_leg_mesh()
	_leg_fl = _make_leg("LegFL", Vector3(-0.085, 0.22, -0.17), leg_mesh)
	_leg_fr = _make_leg("LegFR", Vector3(0.085, 0.22, -0.17), leg_mesh)
	_leg_bl = _make_leg("LegBL", Vector3(-0.085, 0.22, 0.17), leg_mesh)
	_leg_br = _make_leg("LegBR", Vector3(0.085, 0.22, 0.17), leg_mesh)

	_heart_mi = MeshInstance3D.new()
	_heart_mi.name = "HappyHeart"
	_heart_mi.mesh = VisitorMeshes.get_heart_mesh()
	_heart_mi.position = Vector3(0.0, 0.78, -0.18)
	_heart_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_heart_mi.visible = false
	add_child(_heart_mi)

	_bark_player = AudioStreamPlayer3D.new()
	_bark_player.name = "PetBarkSFX"
	_bark_player.bus = &"SFX"
	_bark_player.stream = SocialAudioBank.get_pet_bark_randomizer()
	_bark_player.volume_db = -8.0
	_bark_player.unit_size = 6.0
	_bark_player.max_distance = 22.0
	add_child(_bark_player)


func _make_leg(leg_name: String, pos: Vector3, leg_mesh: ArrayMesh) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = leg_name
	pivot.position = pos
	visual_root.add_child(pivot)
	var mi := MeshInstance3D.new()
	mi.mesh = leg_mesh
	pivot.add_child(mi)
	return pivot
