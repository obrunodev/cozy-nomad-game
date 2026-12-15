class_name JobPropsController
extends Node3D
## Gerencia props físicos dos bicos reais (3 lanternas na ponte, 4 feixes de lenha, entrega na Prainha e carga na bike).

const BRIDGE_LANTERN_LOCAL_XS: Array[float] = [-5.625, 0.0, 5.625]
const BRIDGE_LANTERN_SIDES_Z: Array[float] = [-1.0, 1.0, -1.0]
const FORAGE_BUNDLE_OFFSETS: Array[Vector2] = [
	Vector2(63.5, -11.2),
	Vector2(69.0, -11.6),
	Vector2(69.2, -16.8),
	Vector2(64.4, -16.2),
]
const PRAINHA_DROPOFF_POS: Vector2 = Vector2(43.5, 45.5)

var bridge_lanterns: Array[JobPropNode] = []

var _world: ValleyWorld = null
var _player: PlayerController = null
var _bike: BicycleController = null
var _village: VillageManager = null
var _lighting: WorldLighting = null
var _hud: GameHUD = null

var _lanterns_root: Node3D = null
var _dynamic_root: Node3D = null
var _guide_marker: MeshInstance3D = null
var _sfx_player: AudioStreamPlayer = null
var _mat_bulb_unlit: StandardMaterial3D = null
var _mat_bulb_lit: StandardMaterial3D = null
var _current_hour: float = 8.0
var _bob_time: float = 0.0


func _ready() -> void:
	_lanterns_root = Node3D.new()
	_lanterns_root.name = "BridgeLanterns"
	add_child(_lanterns_root)

	_dynamic_root = Node3D.new()
	_dynamic_root.name = "ActiveJobProps"
	add_child(_dynamic_root)

	_sfx_player = AudioStreamPlayer.new()
	_sfx_player.name = "JobPropSFX"
	_sfx_player.bus = &"SFX"
	_sfx_player.volume_db = -5.0
	add_child(_sfx_player)

	_setup_materials()
	_build_guide_marker()

	if not Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.connect(_on_time_changed)


func _exit_tree() -> void:
	if Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.disconnect(_on_time_changed)


func setup(
	world: ValleyWorld,
	player: PlayerController,
	bike: BicycleController,
	village: VillageManager,
	lighting: WorldLighting = null,
	hud: GameHUD = null
) -> void:
	_world = world
	_player = player
	_bike = bike
	_village = village
	_lighting = lighting
	_hud = hud
	if _lighting != null:
		_current_hour = _lighting.hour
	if _village != null and not _village.job_state_changed.is_connected(sync_to_job_state):
		_village.job_state_changed.connect(sync_to_job_state)
	_build_bridge_lanterns()
	sync_to_job_state()


func is_night_lantern_window(hour: float = -1.0) -> bool:
	var h: float = _current_hour if hour < 0.0 else fposmod(hour, 24.0)
	return h >= 17.5 or h <= 6.5


func sync_to_job_state() -> void:
	_clear_dynamic_props()
	if _village == null or _village.job_board == null:
		if _bike != null:
			_bike.set_delivery_cargo_visible(false)
		return

	var board: JobBoard = _village.job_board
	var job: JobData = board.active_job

	# 1) Carga visível na garupa da bicicleta durante entregas ativas
	if _bike != null:
		_bike.set_delivery_cargo_visible(board.has_active_delivery_cargo())

	# 2) Estado das 3 lanternas da ponte (permanecem acesas após conclusão do bico)
	_refresh_bridge_lanterns(board)

	# 3) Props dinâmicos do bico ativo
	if job != null:
		if job.job_id == &"job_pine_forage":
			_spawn_forage_bundles(board)
		elif job.job_id == &"job_river_delivery":
			_spawn_delivery_dropoff(PRAINHA_DROPOFF_POS, "[E] Entregar Suprimentos")

	_update_guide_marker(0.0)


func _process(delta: float) -> void:
	_bob_time += delta
	_update_guide_marker(delta)


func _on_time_changed(_day: int, hour: float) -> void:
	_current_hour = hour
	_refresh_lantern_lights()


func _build_bridge_lanterns() -> void:
	bridge_lanterns.clear()
	if _lanterns_root == null:
		return
	for ch: Node in _lanterns_root.get_children():
		_lanterns_root.remove_child(ch)
		ch.queue_free()

	var center_x: float = (ValleyLayout.BRIDGE_WEST_X + ValleyLayout.BRIDGE_EAST_X) * 0.5
	var rail_z_mag: float = ValleyLayout.BRIDGE_WIDTH * 0.5 - 0.12
	var post_top_world_y: float = ValleyLayout.BRIDGE_DECK_Y + 1.102

	for i: int in BRIDGE_LANTERN_LOCAL_XS.size():
		var lx: float = center_x + BRIDGE_LANTERN_LOCAL_XS[i]
		var z_side: float = BRIDGE_LANTERN_SIDES_Z[i]
		var lz: float = ValleyLayout.BRIDGE_Z + z_side * rail_z_mag

		var lantern := JobPropNode.new()
		lantern.name = "BridgeLantern_%d" % (i + 1)
		lantern.prop_kind = &"lantern"
		lantern.step_index = i
		lantern.position = Vector3(lx, post_top_world_y, lz)
		lantern.interact_offset = Vector3(0.0, 0.18, 0.0)
		lantern.interacted.connect(_on_prop_interacted)

		var housing := MeshInstance3D.new()
		housing.name = "HousingMesh"
		housing.mesh = PropMeshes.get_lantern_housing_mesh()
		lantern.add_child(housing)

		var bulb := MeshInstance3D.new()
		bulb.name = "BulbMesh"
		var b_box := BoxMesh.new()
		b_box.size = Vector3(0.15, 0.18, 0.15)
		bulb.mesh = b_box
		bulb.position = Vector3(0.0, 0.16, 0.0)
		bulb.material_override = _mat_bulb_unlit
		lantern.add_child(bulb)
		lantern.bulb_mesh = bulb

		var light := OmniLight3D.new()
		light.name = "LanternOmniLight"
		light.position = Vector3(0.0, 0.16, -z_side * 0.35)
		light.light_color = Color(1.0, 0.80, 0.48)
		light.light_energy = 1.65
		light.omni_range = 9.0
		light.shadow_enabled = false
		light.distance_fade_enabled = true
		light.distance_fade_begin = 30.0
		light.visible = false
		lantern.add_child(light)
		lantern.omni_light = light

		_lanterns_root.add_child(lantern)
		bridge_lanterns.append(lantern)


func _refresh_bridge_lanterns(board: JobBoard) -> void:
	var perm_lit: bool = board.are_bridge_lanterns_permanently_lit()
	var job_active: bool = board.active_job != null and board.active_job.job_id == &"job_bridge_lanterns"
	var next_step: int = mini(board.active_progress + 1, 3)

	for i: int in bridge_lanterns.size():
		var l: JobPropNode = bridge_lanterns[i]
		if not is_instance_valid(l):
			continue
		var step_done: bool = job_active and board.is_step_done(i)
		l.is_lit = perm_lit or step_done
		l.interactable_now = job_active and not step_done
		l.prompt_text = "[E] Acender Lanterna (%d/3)" % next_step
		if l.bulb_mesh != null:
			l.bulb_mesh.material_override = _mat_bulb_lit if l.is_lit else _mat_bulb_unlit
	_refresh_lantern_lights()


func _refresh_lantern_lights() -> void:
	var night_on: bool = is_night_lantern_window()
	for l: JobPropNode in bridge_lanterns:
		if not is_instance_valid(l):
			continue
		if l.omni_light != null:
			l.omni_light.visible = l.is_lit and night_on


func _spawn_forage_bundles(board: JobBoard) -> void:
	if _world == null or _dynamic_root == null:
		return
	var next_step: int = mini(board.active_progress + 1, 4)
	for i: int in FORAGE_BUNDLE_OFFSETS.size():
		if board.is_step_done(i):
			continue
		var p2: Vector2 = FORAGE_BUNDLE_OFFSETS[i]
		var hy: float = _world.height_at(p2.x, p2.y)
		var bundle := JobPropNode.new()
		bundle.name = "JobFirewoodBundle_%d" % (i + 1)
		bundle.prop_kind = &"firewood_bundle"
		bundle.step_index = i
		bundle.interactable_now = true
		bundle.interact_offset = Vector3(0.0, 0.35, 0.0)
		bundle.prompt_text = "[E] Recolher Lenha (%d/4)" % next_step
		bundle.position = Vector3(p2.x, hy, p2.y)
		bundle.rotation = Vector3(0.0, float(i) * 0.95, 0.0)
		bundle.interacted.connect(_on_prop_interacted)

		var mi := MeshInstance3D.new()
		mi.name = "BundleMesh"
		mi.mesh = PropMeshes.get_forage_firewood_mesh()
		mi.scale = Vector3(1.30, 1.30, 1.30)
		bundle.add_child(mi)
		_dynamic_root.add_child(bundle)


func _spawn_delivery_dropoff(pos2: Vector2, prompt: String) -> void:
	if _world == null or _dynamic_root == null:
		return
	var hy: float = _world.height_at(pos2.x, pos2.y)
	var drop := JobPropNode.new()
	drop.name = "DeliveryDropoffCrate"
	drop.prop_kind = &"delivery_crate"
	drop.step_index = 0
	drop.interactable_now = true
	drop.interact_offset = Vector3(0.0, 0.55, 0.0)
	drop.prompt_text = prompt
	drop.position = Vector3(pos2.x, hy, pos2.y)
	drop.rotation = Vector3(0.0, deg_to_rad(-35.0), 0.0)
	drop.interacted.connect(_on_prop_interacted)

	var pallet := MeshInstance3D.new()
	pallet.name = "DropoffPalletMesh"
	pallet.mesh = EntityMeshes.get_delivery_pallet_mesh()
	drop.add_child(pallet)
	_dynamic_root.add_child(drop)


func _on_prop_interacted(prop: JobPropNode, _actor: Node) -> void:
	if _village == null or _village.job_board == null or _player == null:
		return
	var board: JobBoard = _village.job_board
	var job: JobData = board.active_job
	if job == null:
		return

	if prop.prop_kind == &"lantern" and job.job_id == &"job_bridge_lanterns":
		var res: Dictionary = board.advance_progress(_player.needs, prop.step_index)
		if bool(res.get("advanced", false)):
			_play_sfx(ProceduralAudioBank.get_lantern_ignite_stream())
			if bool(res.get("completed", false)):
				_village.notify_job_completed(int(res.get("reward", 0)), "Todas as lanternas da ponte foram acesas!")
			else:
				_show_toast("Lanterna acesa (%d/%d)!" % [int(res["progress"]), int(res["required"])])
				sync_to_job_state()
	elif prop.prop_kind == &"firewood_bundle" and job.job_id == &"job_pine_forage":
		var res_f: Dictionary = board.advance_progress(_player.needs, prop.step_index)
		if bool(res_f.get("advanced", false)):
			_play_sfx(ProceduralAudioBank.get_forage_pickup_stream())
			if bool(res_f.get("completed", false)):
				_village.notify_job_completed(int(res_f.get("reward", 0)), "Lenha da Mata Funda recolhida!")
			else:
				_show_toast("Lenha recolhida (%d/%d)!" % [int(res_f["progress"]), int(res_f["required"])])
				sync_to_job_state()
	elif prop.prop_kind == &"delivery_crate" and job.job_id == &"job_river_delivery":
		var reward: int = board.complete_active_job(_player.needs)
		if reward > 0:
			_play_sfx(ProceduralAudioBank.get_forage_pickup_stream())
			_village.notify_job_completed(reward, "Suprimentos entregues na Prainha!")


func _play_sfx(stream: AudioStream) -> void:
	if _sfx_player != null and stream != null and DisplayServer.get_name() != "headless":
		_sfx_player.stream = stream
		_sfx_player.play()


func _show_toast(msg: String) -> void:
	if _hud != null:
		_hud.show_toast(msg, 2.6)


func _clear_dynamic_props() -> void:
	if _dynamic_root == null:
		return
	for ch: Node in _dynamic_root.get_children():
		_dynamic_root.remove_child(ch)
		ch.queue_free()


func _build_guide_marker() -> void:
	var box := BoxMesh.new()
	box.size = Vector3(0.24, 0.24, 0.24)
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(1.0, 0.84, 0.34, 0.72)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.78, 0.28)
	mat.emission_energy_multiplier = 1.1
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_guide_marker = MeshInstance3D.new()
	_guide_marker.name = "JobGuideMarker"
	_guide_marker.mesh = box
	_guide_marker.material_override = mat
	_guide_marker.rotation = Vector3(deg_to_rad(35.0), 0.0, deg_to_rad(45.0))
	_guide_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_guide_marker.visible = false
	add_child(_guide_marker)


func _update_guide_marker(_delta: float) -> void:
	if _guide_marker == null or _village == null or _village.job_board == null or _world == null:
		if _guide_marker != null:
			_guide_marker.visible = false
		return
	var job: JobData = _village.job_board.active_job
	if job == null:
		_guide_marker.visible = false
		return
	var target_2d: Vector2 = job.target_pos
	if _player != null and is_instance_valid(_player):
		var dist: float = Vector2(_player.global_position.x, _player.global_position.z).distance_to(target_2d)
		if dist < 9.5:
			_guide_marker.visible = false
			return
	var hy: float = _world.height_at(target_2d.x, target_2d.y)
	var bob: float = sin(_bob_time * 2.4) * 0.16
	_guide_marker.position = Vector3(target_2d.x, hy + 2.5 + bob, target_2d.y)
	_guide_marker.rotation.y = _bob_time * 1.4
	_guide_marker.visible = true


func _setup_materials() -> void:
	_mat_bulb_unlit = StandardMaterial3D.new()
	_mat_bulb_unlit.albedo_color = Color(0.26, 0.28, 0.30)
	_mat_bulb_unlit.roughness = 0.45

	_mat_bulb_lit = StandardMaterial3D.new()
	_mat_bulb_lit.albedo_color = Color(1.0, 0.90, 0.58)
	_mat_bulb_lit.emission_enabled = true
	_mat_bulb_lit.emission = Color(1.0, 0.78, 0.36)
	_mat_bulb_lit.emission_energy_multiplier = 1.9
	_mat_bulb_lit.roughness = 0.25
