class_name CampManager
extends Node3D
## Gerencia prévia de montagem verde/vermelha, barraca, fogareiro, receitas e modo abrigo.

signal tent_menu_requested(tent: CampTent)
signal stove_menu_requested(stove: CampStove)
signal camp_status_message(text: String)
signal sleep_completed(new_day: int, wake_hour: float)
signal recipe_cooked(recipe_id: StringName)
signal recipe_cooked_detailed(recipe_id: StringName, perfect: bool)
signal tripod_menu_requested(tripod: CampTripod)

const TENT_SCENE: PackedScene = preload("res://scenes/camp/tent.tscn")
const STOVE_SCENE: PackedScene = preload("res://scenes/camp/camp_stove.tscn")
const WAKE_HOUR: float = 6.5

var world: ValleyWorld = null
var player: PlayerController = null
var visitor_manager: VisitorCampManager = null
var cooking: CookingSystem = CookingSystem.new()

var active_tent: CampTent = null
var active_stove: CampStove = null
var current_shelter: Node3D = null
var listening_in_shelter: bool = false
var placed_extra_props: Dictionary[StringName, Node3D] = {}
var active_tripod: CampTripod = null
var _capture: ClipCapture = null
var _lighting: WorldLighting = null
var _weather: WeatherSystem = null
var _hud: GameHUD = null

var placing_kind: StringName = &""
var placement_yaw_offset: float = 0.0
var last_validation: PlacementValidator.ValidationResult = null
var _ghost_mesh: MeshInstance3D = null
var _ghost_mat_ok: StandardMaterial3D = null
var _ghost_mat_bad: StandardMaterial3D = null
var _current_day: int = 1
var _current_hour: float = 22.0
var _ghost_hover_phase: float = 0.0
var _ghost_tilt_roll: float = 0.0
var _ghost_rot_sfx_cd: float = 0.0


func _ready() -> void:
	_ghost_mat_ok = CampPlacementJuiceHelper.make_ghost_material(true)
	_ghost_mat_bad = CampPlacementJuiceHelper.make_ghost_material(false)
	Events.time_changed.connect(_on_time_changed)


func setup(p_world: ValleyWorld, p_player: PlayerController) -> void:
	world = p_world
	player = p_player


func bind_visitor_manager(p_visitor_manager: VisitorCampManager) -> void:
	visitor_manager = p_visitor_manager


## Vincula dependências necessárias para os modos de gravação do Tripé (Issue #17).
func bind_tripod_dependencies(
	p_capture: ClipCapture, p_lighting: WorldLighting, p_weather: WeatherSystem, p_hud: GameHUD
) -> void:
	_capture = p_capture
	_lighting = p_lighting
	_weather = p_weather
	_hud = p_hud
	if _lighting != null:
		_current_day = _lighting.day_count
		_current_hour = _lighting.hour


func is_tripod_recording() -> bool:
	return active_tripod != null and is_instance_valid(active_tripod) and active_tripod.is_recording()


func cancel_tripod_recording(reason: String = "Gravação no tripé encerrada.") -> void:
	if is_tripod_recording():
		active_tripod.cancel_recording(reason)


func start_tripod_vlog(tripod: CampTripod) -> bool:
	if tripod == null or player == null:
		return false
	return tripod.start_vlog(player, _capture, _hud)


func start_tripod_timelapse(tripod: CampTripod) -> bool:
	if tripod == null or player == null:
		return false
	return tripod.start_timelapse(player, _capture, _lighting, _weather, _hud)


func get_placed_extra_prop(kind: StringName) -> Node3D:
	var norm: StringName = CampPropCatalog.normalize_id(kind)
	var node: Node3D = placed_extra_props.get(norm, null)
	if node != null and is_instance_valid(node):
		return node
	return null


func has_placed_extra_prop(kind: StringName) -> bool:
	return get_placed_extra_prop(kind) != null


func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	if active_stove != null and is_instance_valid(active_stove):
		player.near_campfire = player.global_position.distance_to(active_stove.global_position) <= 6.5
	else:
		player.near_campfire = false

	if not placing_kind.is_empty():
		var fx: Vector2 = CampPlacementJuiceHelper.update_ghost_fx(
			delta, _ghost_hover_phase, _ghost_tilt_roll, _ghost_mat_ok, _ghost_mat_bad
		)
		_ghost_hover_phase = fx.x
		_ghost_tilt_roll = fx.y
		_ghost_rot_sfx_cd = maxf(0.0, _ghost_rot_sfx_cd - delta)
		_update_ghost_in_front_of_player()


func has_any_tent_in_inventory() -> bool:
	if player == null:
		return false
	return player.inventory.has_item(&"tent_igloo") or player.inventory.has_item(&"tent")


func get_best_tent_tier() -> int:
	if active_tent != null and is_instance_valid(active_tent) and active_tent.tent_tier >= 1:
		return active_tent.tent_tier
	if player != null and player.inventory.has_item(&"tent_igloo"):
		return 1
	return 0


func start_placing(kind: StringName) -> bool:
	if player == null or world == null:
		return false
	var norm: StringName = CampPropCatalog.normalize_id(kind)
	if norm == &"tent" and (active_tent != null or not has_any_tent_in_inventory()):
		camp_status_message.emit("Barraca indisponível na mochila.")
		return false
	if norm == &"camp_stove" and (active_stove != null or not player.inventory.has_item(&"camp_stove")):
		camp_status_message.emit("Fogareiro indisponível na mochila.")
		return false
	if CampPropCatalog.is_extra_prop(norm):
		if has_placed_extra_prop(norm):
			camp_status_message.emit("%s já está montado no acampamento." % CampPropCatalog.get_display_name(norm))
			return false
		if not player.inventory.has_item(norm):
			camp_status_message.emit("%s indisponível na mochila." % CampPropCatalog.get_display_name(norm))
			return false

	placing_kind = norm
	placement_yaw_offset = 0.0
	_ghost_mesh = CampPlacementJuiceHelper.ensure_ghost_mesh(self, _ghost_mesh, norm, get_best_tent_tier())
	_update_ghost_in_front_of_player()
	return true


func cancel_placing() -> void:
	placing_kind = &""
	placement_yaw_offset = 0.0
	_ghost_hover_phase = 0.0
	_ghost_tilt_roll = 0.0
	_ghost_rot_sfx_cd = 0.0
	if _ghost_mesh != null:
		_ghost_mesh.visible = false


## Gira a orientação da prévia (barraca ou fogareiro) antes de confirmar a montagem.
func rotate_placement(delta_rad: float) -> void:
	if placing_kind.is_empty():
		return
	placement_yaw_offset = wrapf(placement_yaw_offset + delta_rad, -PI, PI)
	_ghost_tilt_roll = clampf(_ghost_tilt_roll + clampf(delta_rad * 0.25, -0.06, 0.06), -0.10, 0.10)
	if absf(delta_rad) > 0.001 and _ghost_rot_sfx_cd <= 0.0:
		UIAudioBank.play_sfx(self, UIAudioBank.get_placement_tick_stream(), -10.0)
		_ghost_rot_sfx_cd = 0.06 if absf(delta_rad) >= deg_to_rad(10.0) else 0.11
	_update_ghost_in_front_of_player()


## Atualiza o ghost diretamente em uma posição/rotação específica (usado em preview e testes).
func update_ghost_at(world_xz: Vector2, yaw: float) -> PlacementValidator.ValidationResult:
	var footprint: Vector3 = _footprint_for(placing_kind)
	var exclude: Array[RID] = []
	if player != null:
		exclude.append(player.get_rid())
	var occ_lots: Array[StringName] = []
	if visitor_manager != null and is_instance_valid(visitor_manager):
		occ_lots = visitor_manager.get_occupied_lot_ids()
	last_validation = PlacementValidator.validate_placement(
		get_world_3d(), world.terrain, world.layout, world_xz, yaw, footprint, exclude, occ_lots
	)
	if _ghost_mesh != null:
		_ghost_mesh.visible = true
		var hover_y: float = CampPlacementJuiceHelper.compute_ghost_hover_y(_ghost_hover_phase)
		_ghost_mesh.global_position = Vector3(world_xz.x, last_validation.ground_y + hover_y, world_xz.y)
		_ghost_mesh.global_rotation = Vector3(0.0, yaw, _ghost_tilt_roll)
		_ghost_mesh.material_override = _ghost_mat_ok if last_validation.valid else _ghost_mat_bad
	return last_validation


func confirm_placing() -> bool:
	if placing_kind.is_empty() or _ghost_mesh == null or last_validation == null:
		return false
	if not last_validation.valid:
		camp_status_message.emit(last_validation.reason)
		return false
	var pos := Vector2(_ghost_mesh.global_position.x, _ghost_mesh.global_position.z)
	var yaw: float = _ghost_mesh.global_rotation.y
	var kind: StringName = placing_kind
	cancel_placing()
	return place_at(kind, pos, yaw, true, true)


func place_at(
	kind: StringName,
	world_xz: Vector2,
	yaw: float,
	consume_inventory: bool = true,
	interactive_juice: bool = false
) -> bool:
	if world == null or player == null:
		return false
	var norm: StringName = CampPropCatalog.normalize_id(kind)
	if consume_inventory:
		if norm == &"tent":
			if not has_any_tent_in_inventory():
				return false
		elif not player.inventory.has_item(norm):
			return false
	var exclude: Array[RID] = [player.get_rid()]
	var occ_lots: Array[StringName] = []
	if visitor_manager != null and is_instance_valid(visitor_manager):
		occ_lots = visitor_manager.get_occupied_lot_ids()
	var validation: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		get_world_3d(), world.terrain, world.layout, world_xz, yaw, _footprint_for(norm), exclude, occ_lots
	)
	last_validation = validation
	if not validation.valid:
		camp_status_message.emit(validation.reason)
		return false

	if norm == &"tent":
		if active_tent != null:
			return false
		var tier: int = 1 if player.inventory.has_item(&"tent_igloo") else 0
		var item_key: StringName = &"tent_igloo" if tier >= 1 else &"tent"
		if consume_inventory:
			player.inventory.remove_item(item_key, 1)
		var tent: CampTent = TENT_SCENE.instantiate() as CampTent
		tent.name = "ActiveTent"
		tent.tent_tier = tier
		add_child(tent)
		tent.set_tent_tier(tier)
		tent.global_position = Vector3(world_xz.x, validation.ground_y, world_xz.y)
		tent.global_rotation = Vector3(0.0, yaw, 0.0)
		tent.interaction_requested.connect(_on_tent_interacted)
		active_tent = tent
		if interactive_juice:
			CampPlacementJuiceHelper.on_prop_placed(self, norm, tent, tent.global_position, CampTent.FOOTPRINT_SIZE, player)
		camp_status_message.emit("Barraca Iglu Conforto montada!" if tier >= 1 else "Barraca clássica montada!")
		return true

	if norm == &"camp_stove":
		if active_stove != null:
			return false
		if consume_inventory:
			player.inventory.remove_item(&"camp_stove", 1)
		var stove: CampStove = STOVE_SCENE.instantiate() as CampStove
		stove.name = "ActiveCampStove"
		add_child(stove)
		stove.global_position = Vector3(world_xz.x, validation.ground_y, world_xz.y)
		stove.global_rotation = Vector3(0.0, yaw, 0.0)
		stove.interaction_requested.connect(_on_stove_interacted)
		active_stove = stove
		if interactive_juice:
			CampPlacementJuiceHelper.on_prop_placed(self, norm, stove, stove.global_position, CampStove.FOOTPRINT_SIZE, player)
		camp_status_message.emit("Fogareiro aceso!")
		return true

	if CampPropCatalog.is_extra_prop(norm):
		return _spawn_extra_prop(norm, world_xz, yaw, validation.ground_y, consume_inventory, interactive_juice)

	return false


func pack_tent() -> bool:
	if active_tent == null or player == null:
		return false
	var tier: int = active_tent.tent_tier
	if current_shelter == active_tent:
		exit_shelter()
	var old_tent: CampTent = active_tent
	active_tent = null
	if old_tent.get_parent() != null:
		old_tent.get_parent().remove_child(old_tent)
	old_tent.queue_free()
	var item_key: StringName = &"tent_igloo" if tier >= 1 else &"tent"
	player.inventory.add_item(item_key, 1)
	CampPlacementJuiceHelper.play_pack_sfx(self)
	camp_status_message.emit("Barraca recolhida para a mochila.")
	return true


func pack_stove() -> bool:
	if active_stove == null or player == null:
		return false
	var old_stove: CampStove = active_stove
	active_stove = null
	if old_stove.get_parent() != null:
		old_stove.get_parent().remove_child(old_stove)
	old_stove.queue_free()
	player.inventory.add_item(&"camp_stove", 1)
	CampPlacementJuiceHelper.play_pack_sfx(self)
	camp_status_message.emit("Fogareiro recolhido para a mochila.")
	return true


func pack_extra_prop(kind: StringName) -> bool:
	var norm: StringName = CampPropCatalog.normalize_id(kind)
	var prop: Node3D = get_placed_extra_prop(norm)
	if prop == null or player == null:
		return false
	if player.inventory.free_units() < 1:
		camp_status_message.emit("Mochila cheia! Libere espaço para recolher %s." % CampPropCatalog.get_display_name(norm))
		return false
	if prop is CampTripod:
		(prop as CampTripod).cancel_recording("")
		if active_tripod == prop:
			active_tripod = null
	if prop is CampFoldingChair and player.active_relax_spot == prop:
		PlayerSeatHelper.stand_up_from_relax_spot(player)
	placed_extra_props.erase(norm)
	if prop.get_parent() != null:
		prop.get_parent().remove_child(prop)
	prop.queue_free()
	player.inventory.add_item(norm, 1)
	CampPlacementJuiceHelper.play_pack_sfx(self)
	camp_status_message.emit(String(CampPropCatalog.get_spec(norm).get("packed_toast", "Equipamento recolhido.")))
	return true


func clear_extra_props() -> void:
	cancel_tripod_recording("")
	for norm: StringName in placed_extra_props.keys():
		var prop: Node3D = placed_extra_props[norm]
		if prop != null and is_instance_valid(prop):
			if prop is CampFoldingChair and player != null and player.active_relax_spot == prop:
				PlayerSeatHelper.stand_up_from_relax_spot(player)
			if prop.get_parent() != null:
				prop.get_parent().remove_child(prop)
			prop.queue_free()
	placed_extra_props.clear()
	active_tripod = null


func serialize_extra_props() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for norm: StringName in CampPropCatalog.all_ids():
		var prop: Node3D = get_placed_extra_prop(norm)
		if prop == null:
			continue
		var p: Vector3 = prop.global_position
		out.append({
			"id": String(norm),
			"pos": [p.x, p.z],
			"yaw": prop.global_rotation.y,
		})
	return out


func restore_extra_props(raw_list: Array) -> void:
	clear_extra_props()
	for entry: Variant in raw_list:
		if not (entry is Dictionary):
			continue
		var ed: Dictionary = entry as Dictionary
		var norm: StringName = CampPropCatalog.normalize_id(StringName(String(ed.get("id", ""))))
		if not CampPropCatalog.is_extra_prop(norm):
			continue
		var pos_arr: Variant = ed.get("pos", [])
		if not (pos_arr is Array) or (pos_arr as Array).size() < 2:
			continue
		var arr: Array = pos_arr as Array
		var xz := Vector2(float(arr[0]), float(arr[1]))
		var yaw: float = float(ed.get("yaw", 0.0))
		if not place_at(norm, xz, yaw, false) and world != null:
			var gy: float = world.height_at(xz.x, xz.y)
			_spawn_extra_prop(norm, xz, yaw, gy, false)


func cook_recipe(recipe_id: StringName, perfect: bool = false) -> bool:
	if player == null:
		return false
	var recipe: RecipeData = cooking.get_recipe(recipe_id)
	if recipe == null:
		return false
	var ok: bool = cooking.cook(recipe, player.inventory, player.needs, perfect)
	if ok:
		if active_stove != null and is_instance_valid(active_stove):
			active_stove.play_cooking_feedback()
		recipe_cooked.emit(recipe_id)
		recipe_cooked_detailed.emit(recipe_id, perfect)
		if perfect:
			camp_status_message.emit("★ %s Caprichado! (+35%% conforto, buff Bem Alimentado)" % recipe.display_name)
		else:
			camp_status_message.emit("Você preparou %s!" % recipe.display_name)
	else:
		camp_status_message.emit("Faltam ingredientes para %s." % recipe.display_name)
	return ok


func add_firewood_to_communal_firepit() -> bool:
	if player == null:
		return false
	if not player.inventory.remove_item(&"firewood", 1):
		camp_status_message.emit("Você precisa de 1x Lenha / Galhos Secos na mochila.")
		return false
	player.needs.apply_meal(0.0, 18.0, 4.0)
	CampPlacementJuiceHelper.on_firewood_added(self)
	camp_status_message.emit("Lenha na Fogueira Coletiva! Chamas aquecem o camping (+18 Conforto).")
	return true


func enter_tent_shelter(tent: CampTent) -> void:
	if tent == null or player == null:
		return
	cancel_tripod_recording("Gravação no tripé encerrada ao entrar na barraca.")
	current_shelter = tent
	listening_in_shelter = false
	player.enter_state(PlayerController.PlayerState.CAMP_SHELTER)
	# Posiciona a câmera na âncora interna olhando para a abertura frontal (-Z)
	var eye_offset: float = PlayerController.EYE_HEIGHT_FOOT
	var anchor_pos: Vector3 = tent.inside_anchor.global_position
	player.teleport_to(anchor_pos - Vector3(0.0, eye_offset, 0.0), tent.global_rotation.y)
	Events.shelter_entered.emit(&"tent")


func enter_car_shelter(car: Node3D, inside_anchor: Marker3D) -> void:
	if car == null or player == null:
		return
	cancel_tripod_recording("Gravação no tripé encerrada ao entrar no carro.")
	current_shelter = car
	listening_in_shelter = false
	player.enter_state(PlayerController.PlayerState.CAMP_SHELTER)
	var eye_offset: float = PlayerController.EYE_HEIGHT_FOOT
	var anchor_pos: Vector3 = inside_anchor.global_position if inside_anchor != null else car.global_position + Vector3(0.0, 1.15, 0.0)
	player.teleport_to(anchor_pos - Vector3(0.0, eye_offset, 0.0), car.global_rotation.y)
	Events.shelter_entered.emit(&"car")


func set_listening_to_night(enabled: bool) -> void:
	listening_in_shelter = enabled
	if enabled:
		camp_status_message.emit("Curtindo o som da noite... ([E] opções · [Tab] gravar)")


func sleep_until_morning(shelter_quality: float = 1.0) -> void:
	if player == null:
		return
	var hours_to_sleep: float = WAKE_HOUR - _current_hour
	var next_day: int = _current_day
	if hours_to_sleep <= 1.0:
		hours_to_sleep += 24.0
		next_day += 1
	hours_to_sleep = clampf(hours_to_sleep, 4.0, 11.0)

	player.needs.apply_sleep(hours_to_sleep, shelter_quality)
	_current_day = next_day
	_current_hour = WAKE_HOUR
	listening_in_shelter = false
	Events.time_changed.emit(_current_day, _current_hour)
	sleep_completed.emit(_current_day, _current_hour)
	camp_status_message.emit("Bom dia! Dia %d · 06:30." % _current_day)


func exit_shelter() -> void:
	if player == null or current_shelter == null:
		return
	var exit_pos: Vector3 = current_shelter.global_position + Vector3(0.0, 0.1, -2.0)
	var exit_yaw: float = current_shelter.global_rotation.y
	var shelter_type: StringName = &"tent" if current_shelter is CampTent else &"car"
	if current_shelter is CampTent:
		var t: CampTent = current_shelter as CampTent
		exit_pos = t.exit_anchor.global_position
	elif current_shelter.get_node_or_null("ExitAnchor") != null:
		exit_pos = (current_shelter.get_node("ExitAnchor") as Node3D).global_position

	current_shelter = null
	listening_in_shelter = false
	player.enter_state(PlayerController.PlayerState.ON_FOOT)
	player.teleport_to(exit_pos, exit_yaw)
	Events.shelter_exited.emit(shelter_type)


func _update_ghost_in_front_of_player() -> void:
	if player == null or world == null:
		return
	var fwd: Vector3 = player.get_aim_forward()
	fwd.y = 0.0
	if fwd.length_squared() < 0.001:
		fwd = Vector3.FORWARD
	fwd = fwd.normalized()
	var dist: float = 3.6 if placing_kind == &"tent" else (
		CampPropCatalog.get_place_distance(placing_kind) if CampPropCatalog.is_extra_prop(placing_kind) else 2.5
	)
	var target_pos: Vector3 = player.global_position + fwd * dist
	var yaw: float = wrapf(player.get_aim_yaw() + PI + placement_yaw_offset, -PI, PI)
	update_ghost_at(Vector2(target_pos.x, target_pos.z), yaw)


func _footprint_for(kind: StringName) -> Vector3:
	if kind == &"tent":
		return CampTent.FOOTPRINT_SIZE
	if CampPropCatalog.is_extra_prop(kind):
		return CampPropCatalog.get_footprint(kind)
	return CampStove.FOOTPRINT_SIZE


func _spawn_extra_prop(
	norm: StringName,
	world_xz: Vector2,
	yaw: float,
	ground_y: float,
	consume_inventory: bool,
	interactive_juice: bool = false
) -> bool:
	if has_placed_extra_prop(norm):
		return false
	var prop: Node3D = CampPropCatalog.instantiate_prop(norm)
	if prop == null:
		return false
	if consume_inventory:
		player.inventory.remove_item(norm, 1)
	prop.name = "ExtraProp_%s" % String(norm)
	add_child(prop)
	prop.global_position = Vector3(world_xz.x, ground_y, world_xz.y)
	prop.global_rotation = Vector3(0.0, yaw, 0.0)
	placed_extra_props[norm] = prop
	if prop is CampLights:
		var lights := prop as CampLights
		lights.sync_time(_current_hour)
		lights.status_message.connect(_on_prop_status_message)
	elif prop is CampRadio:
		(prop as CampRadio).station_changed.connect(_on_radio_station_changed)
	elif prop is CampTripod:
		active_tripod = prop as CampTripod
		active_tripod.interaction_requested.connect(_on_tripod_interacted)
	elif prop is CampDecorProp:
		(prop as CampDecorProp).status_message.connect(_on_prop_status_message)
	if interactive_juice:
		CampPlacementJuiceHelper.on_prop_placed(self, norm, prop, prop.global_position, CampPropCatalog.get_footprint(norm), player)
	camp_status_message.emit(String(CampPropCatalog.get_spec(norm).get("placed_toast", "Equipamento montado!")))
	return true


func _on_prop_status_message(text: String) -> void:
	camp_status_message.emit(text)


func _on_radio_station_changed(_station_idx: int, label: String) -> void:
	camp_status_message.emit(label)


func _on_tripod_interacted(tripod: CampTripod, _actor: Node) -> void:
	tripod_menu_requested.emit(tripod)


func _on_tent_interacted(tent: CampTent, _actor: Node) -> void:
	enter_tent_shelter(tent)
	tent_menu_requested.emit(tent)


func _on_stove_interacted(stove: CampStove, _actor: Node) -> void:
	stove_menu_requested.emit(stove)


func _on_time_changed(day: int, hour: float) -> void:
	_current_day = day
	_current_hour = hour
