class_name RareNightVisuals
extends Node3D
## Resposta visual sutil (zero terror) aos eventos noturnos raros do AmbienceDirector:
## silhueta alta de coruja acima das copas e olhinhos âmbar breves que somem ao aproximar ou iluminar.

var owl_silhouette: Node3D = null
var rare_eyes_node: Node3D = null

var _world: ValleyWorld = null
var _player: PlayerController = null
var _elapsed: float = 0.0
var _owl_active: bool = false
var _owl_t: float = 0.0
var _owl_start: Vector3 = Vector3.ZERO
var _owl_end: Vector3 = Vector3.ZERO
var _owl_wings: Array[Node3D] = []
var _eyes_active: bool = false
var _eyes_timer: float = 0.0
var _eyes_pos: Vector3 = Vector3.ZERO


func setup(world: ValleyWorld, player: PlayerController) -> void:
	_world = world
	_player = player
	_build_visuals()


func trigger_event(event_id: StringName, world_pos: Vector3, viewer_pos: Vector3) -> void:
	if event_id == &"owl_call" and owl_silhouette != null:
		var base_y: float = _world.height_at(world_pos.x, world_pos.z) if _world != null else world_pos.y
		var fly_dir := Vector3(1.0, 0.0, 0.35).normalized()
		_owl_start = Vector3(world_pos.x, base_y + 12.5, world_pos.z) - fly_dir * 16.0
		_owl_end = Vector3(world_pos.x, base_y + 13.5, world_pos.z) + fly_dir * 16.0
		_owl_t = 0.0
		_owl_active = true
		owl_silhouette.visible = true
	elif (event_id == &"distant_animal" or event_id == &"branch_snap") and rare_eyes_node != null:
		var to_ev := Vector2(world_pos.x - viewer_pos.x, world_pos.z - viewer_pos.z)
		var dist: float = clampf(to_ev.length(), 16.0, 32.0)
		var dir2: Vector2 = to_ev.normalized() if to_ev.length_squared() > 0.01 else Vector2(0.0, -1.0)
		var ex: float = viewer_pos.x + dir2.x * dist
		var ez: float = viewer_pos.z + dir2.y * dist
		var ey: float = (_world.height_at(ex, ez) if _world != null else viewer_pos.y) + 0.65
		_eyes_pos = Vector3(ex, ey, ez)
		_eyes_timer = 2.5
		_eyes_active = true
		rare_eyes_node.global_position = _eyes_pos
		rare_eyes_node.visible = true


func step(delta: float, viewer_pos: Vector3) -> void:
	_elapsed += delta
	if _owl_active and owl_silhouette != null:
		_owl_t += delta / 4.2
		if _owl_t >= 1.0:
			_owl_active = false
			owl_silhouette.visible = false
		else:
			var opos: Vector3 = _owl_start.lerp(_owl_end, _owl_t) + Vector3(0.0, sin(_owl_t * PI) * 1.6, 0.0)
			var dir: Vector3 = (_owl_end - _owl_start).normalized()
			owl_silhouette.look_at_from_position(opos, opos + dir, Vector3.UP)
			var wing_ang: float = sin(_elapsed * 7.5) * 0.42
			if _owl_wings.size() == 2:
				_owl_wings[0].rotation.z = wing_ang
				_owl_wings[1].rotation.z = -wing_ang

	if _eyes_active and rare_eyes_node != null:
		_eyes_timer -= delta
		var dist: float = viewer_pos.distance_to(_eyes_pos)
		if _eyes_timer <= 0.0 or dist < 12.0 or _is_player_shining_light_at(_eyes_pos):
			_eyes_active = false
			rare_eyes_node.visible = false
		else:
			rare_eyes_node.look_at(viewer_pos + Vector3(0.0, 1.3, 0.0), Vector3.UP)
			var blink_cycle: float = fmod(2.5 - _eyes_timer, 1.25)
			var lid_y: float = 0.12 if (blink_cycle > 0.92 and blink_cycle < 1.08) else 1.0
			rare_eyes_node.scale = Vector3(1.0, lid_y, 1.0)


func _is_player_shining_light_at(target_pos: Vector3) -> bool:
	if _player == null or not is_instance_valid(_player):
		return false
	var light_on: bool = _player.is_flashlight_on()
	var origin: Vector3 = _player.camera.global_position if _player.camera != null else _player.global_position
	var fwd: Vector3 = (-_player.camera.global_transform.basis.z) if _player.camera != null else _player.get_aim_forward()
	if _player.current_state == PlayerController.PlayerState.RIDING_BIKE and _player.active_bike is BicycleController:
		var bike: BicycleController = _player.active_bike as BicycleController
		if bike.is_headlight_on():
			light_on = true
			origin = bike.global_position + Vector3(0.0, 1.0, 0.0)
			fwd = -bike.global_transform.basis.z
	if not light_on:
		return false
	var delta_v: Vector3 = target_pos - origin
	if delta_v.length() > 34.0 or delta_v.length() < 0.1:
		return false
	return fwd.normalized().dot(delta_v.normalized()) >= 0.88


func _build_visuals() -> void:
	owl_silhouette = Node3D.new()
	owl_silhouette.name = "RareOwlSilhouette"
	owl_silhouette.visible = false
	add_child(owl_silhouette)
	var owl_mat := StandardMaterial3D.new()
	owl_mat.albedo_color = Color(0.11, 0.10, 0.13)
	owl_mat.roughness = 0.95
	owl_silhouette.add_child(_make_box_mi(Vector3(0.28, 0.22, 0.55), owl_mat))
	_owl_wings.clear()
	for side: float in [-1.0, 1.0]:
		var wp := Node3D.new()
		wp.position = Vector3(side * 0.12, 0.03, 0.0)
		var wmi := _make_box_mi(Vector3(0.58, 0.04, 0.28), owl_mat)
		wmi.position = Vector3(side * 0.28, 0.0, 0.0)
		wp.add_child(wmi)
		owl_silhouette.add_child(wp)
		_owl_wings.append(wp)

	rare_eyes_node = Node3D.new()
	rare_eyes_node.name = "RareAmberEyes"
	rare_eyes_node.visible = false
	add_child(rare_eyes_node)
	var eye_mat := StandardMaterial3D.new()
	eye_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	eye_mat.albedo_color = Color(1.0, 0.72, 0.22)
	eye_mat.disable_fog = true
	var eye_sphere := SphereMesh.new()
	eye_sphere.radius = 0.032
	eye_sphere.height = 0.064
	eye_sphere.radial_segments = 6
	eye_sphere.rings = 4
	eye_sphere.material = eye_mat
	for sx: float in [-0.055, 0.055]:
		var emi := MeshInstance3D.new()
		emi.mesh = eye_sphere
		emi.position = Vector3(sx, 0.0, 0.0)
		emi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		rare_eyes_node.add_child(emi)


func _make_box_mi(size: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
