class_name ForageManager
extends Node3D
## Gerencia spawn determinístico diário e coleta física na mata (cogumelos 2x pós-chuva, ervas, amoras e lenha).
## Respeita estritamente SurfaceMask e ValleyLayout e persiste collected_today contra exploit de save/load.

const FORAGE_SEED: int = 202614
const MUSHROOM_BASE_COUNT: int = 5
const MUSHROOM_RAIN_COUNT: int = 10
const HERB_COUNT: int = 5
const BERRY_COUNT: int = 6
const FIREWOOD_COUNT: int = 6

var current_day: int = 1
var collected_today: Array[String] = []

var _world: ValleyWorld = null
var _player: PlayerController = null
var _weather: WeatherSystem = null
var _hud: GameHUD = null
var _nodes_root: Node3D = null
var _active_nodes: Array[ForageNode] = []
var _pickup_sfx: AudioStreamPlayer = null
var _planned_mushroom_slots: Array[Dictionary] = []


func _ready() -> void:
	_nodes_root = Node3D.new()
	_nodes_root.name = "ForageNodes"
	add_child(_nodes_root)

	_pickup_sfx = AudioStreamPlayer.new()
	_pickup_sfx.name = "ForagePickupSFX"
	_pickup_sfx.bus = &"SFX"
	_pickup_sfx.stream = ProceduralAudioBank.get_forage_pickup_stream()
	_pickup_sfx.volume_db = -5.0
	add_child(_pickup_sfx)

	if not Events.day_started.is_connected(_on_day_started):
		Events.day_started.connect(_on_day_started)
	if not Events.weather_changed.is_connected(_on_weather_changed):
		Events.weather_changed.connect(_on_weather_changed)


func _exit_tree() -> void:
	if Events.day_started.is_connected(_on_day_started):
		Events.day_started.disconnect(_on_day_started)
	if Events.weather_changed.is_connected(_on_weather_changed):
		Events.weather_changed.disconnect(_on_weather_changed)


func setup(
	world: ValleyWorld,
	player: PlayerController = null,
	weather: WeatherSystem = null,
	hud: GameHUD = null,
	initial_day: int = 1
) -> void:
	_world = world
	_player = player
	_weather = weather
	_hud = hud
	refresh_for_day(initial_day, _is_raining_now())


func get_active_nodes() -> Array[ForageNode]:
	var valid: Array[ForageNode] = []
	for fn: ForageNode in _active_nodes:
		if is_instance_valid(fn) and not fn.collected:
			valid.append(fn)
	return valid


func get_active_nodes_of_item(item_id: StringName) -> Array[ForageNode]:
	var out: Array[ForageNode] = []
	for fn: ForageNode in get_active_nodes():
		if fn.item_id == item_id:
			out.append(fn)
	return out


func is_rain_mushroom_boost_active(day: int, is_raining: bool) -> bool:
	if is_raining:
		return true
	if _weather != null and _weather.forecast != null:
		return _weather.forecast.had_rain_previous_day(day)
	return false


func refresh_for_day(day: int, is_raining: bool = false) -> void:
	var target_day: int = maxi(1, day)
	if target_day != current_day:
		collected_today.clear()
		current_day = target_day

	_clear_all_nodes()
	_planned_mushroom_slots.clear()
	if _world == null or _world.terrain == null or _world.layout == null:
		return

	var placed_xz: Array[Vector2] = []
	var rain_boost: bool = is_rain_mushroom_boost_active(current_day, is_raining)

	# 1) Cogumelos da Mata (5 normais, 10 quando choveu ontem ou está chovendo)
	var mush_rng := _make_sub_rng(current_day, 101)
	_planned_mushroom_slots = _plan_mushroom_slots(mush_rng, placed_xz)
	var mush_target: int = MUSHROOM_RAIN_COUNT if rain_boost else MUSHROOM_BASE_COUNT
	var mush_limit: int = mini(mush_target, _planned_mushroom_slots.size())
	for idx: int in mush_limit:
		_spawn_slot_if_uncollected(_planned_mushroom_slots[idx])

	# 2) Ervas para Chá nas margens verdes próximas ao Poço e Riacho
	var herb_rng := _make_sub_rng(current_day, 202)
	var herb_slots: Array[Dictionary] = _plan_herb_slots(herb_rng, placed_xz)
	for slot: Dictionary in herb_slots:
		_spawn_slot_if_uncollected(slot)

	# 3) Amoras Silvestres junto aos arbustos
	var berry_rng := _make_sub_rng(current_day, 303)
	var berry_slots: Array[Dictionary] = _plan_berry_slots(berry_rng, placed_xz)
	for slot: Dictionary in berry_slots:
		_spawn_slot_if_uncollected(slot)

	# 4) Lenha / Galhos Secos na Clareira da Mata Funda e bosque oeste
	var wood_rng := _make_sub_rng(current_day, 404)
	var wood_slots: Array[Dictionary] = _plan_firewood_slots(wood_rng, placed_xz)
	for slot: Dictionary in wood_slots:
		_spawn_slot_if_uncollected(slot)


func collect_node(node: ForageNode, actor: Node) -> bool:
	if node == null or not is_instance_valid(node) or node.collected:
		return false
	var inv: Inventory = _resolve_inventory(actor)
	if inv == null:
		return false
	if inv.free_units() < node.quantity:
		if _hud != null:
			_hud.show_toast("Mochila cheia! Venda coleta na Cantina ou consuma um lanche.", 3.0)
		return false
	if not inv.add_item(node.item_id, node.quantity):
		return false

	node.collected = true
	if not node.forage_id.is_empty() and not collected_today.has(node.forage_id):
		collected_today.append(node.forage_id)

	if _pickup_sfx != null and DisplayServer.get_name() != "headless":
		_pickup_sfx.play()
	if actor is PlayerController:
		(actor as PlayerController).play_avatar_gesture(&"forage")
	if _hud != null:
		_hud.show_toast("+%d %s" % [node.quantity, node.display_name], 2.4)

	_active_nodes.erase(node)
	node.play_collect_pop_and_free()
	return true


func to_dict() -> Dictionary[String, Variant]:
	var col_out: Array[String] = []
	for fid: String in collected_today:
		if not fid.is_empty() and not col_out.has(fid):
			col_out.append(fid)
	var out: Dictionary[String, Variant] = {
		"day": current_day,
		"collected_today": col_out,
	}
	return out


func from_dict(data: Dictionary, fallback_day: int = 1, is_raining: bool = false) -> void:
	collected_today.clear()
	if data.is_empty():
		current_day = maxi(1, fallback_day)
	else:
		current_day = maxi(1, int(data.get("day", fallback_day)))
		var raw_col: Variant = data.get("collected_today", [])
		if raw_col is Array:
			for entry: Variant in (raw_col as Array):
				if entry is String:
					var fid: String = String(entry)
					if not fid.is_empty() and not collected_today.has(fid):
						collected_today.append(fid)
	refresh_for_day(current_day, is_raining)


func _on_day_started(new_day: int, _event_id: StringName) -> void:
	refresh_for_day(new_day, _is_raining_now())


func _on_weather_changed(weather_id: StringName) -> void:
	if weather_id == &"rain" and _planned_mushroom_slots.size() > MUSHROOM_BASE_COUNT:
		for idx: int in range(MUSHROOM_BASE_COUNT, mini(MUSHROOM_RAIN_COUNT, _planned_mushroom_slots.size())):
			var slot: Dictionary = _planned_mushroom_slots[idx]
			var fid: String = String(slot["id"])
			if not _has_spawned_id(fid):
				_spawn_slot_if_uncollected(slot)


func _has_spawned_id(fid: String) -> bool:
	for fn: ForageNode in _active_nodes:
		if is_instance_valid(fn) and fn.forage_id == fid:
			return true
	return false


func _is_raining_now() -> bool:
	return _weather != null and _weather.current_weather == WeatherSystem.WeatherKind.RAIN


func _clear_all_nodes() -> void:
	_active_nodes.clear()
	if _nodes_root == null:
		return
	for ch: Node in _nodes_root.get_children():
		_nodes_root.remove_child(ch)
		ch.queue_free()


func _spawn_slot_if_uncollected(slot: Dictionary) -> void:
	var fid: String = String(slot["id"])
	if collected_today.has(fid):
		return
	var pos2: Vector2 = slot["pos"] as Vector2
	var hy: float = _world.height_at(pos2.x, pos2.y)
	var node := ForageNode.new()
	node.name = "Forage_" + fid
	node.configure(
		fid,
		slot["item_id"] as StringName,
		String(slot["name"]),
		int(slot.get("qty", 1))
	)
	node.position = Vector3(pos2.x, hy, pos2.y)
	node.rotation = Vector3(0.0, float(slot.get("yaw", 0.0)), 0.0)
	node.collected_requested.connect(_on_node_collected_requested)
	_nodes_root.add_child(node)
	_active_nodes.append(node)


func _on_node_collected_requested(node: ForageNode, actor: Node) -> void:
	collect_node(node, actor)


func _plan_mushroom_slots(rng: RandomNumberGenerator, placed_xz: Array[Vector2]) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var anchors: Array[Vector2] = _collect_stump_and_log_anchors(rng)
	for a_pos: Vector2 in anchors:
		if slots.size() >= MUSHROOM_RAIN_COUNT:
			break
		for _try: int in 4:
			var ang: float = rng.randf_range(0.0, TAU)
			var dist: float = rng.randf_range(1.05, 2.35)
			var cx: float = a_pos.x + cos(ang) * dist
			var cz: float = a_pos.y + sin(ang) * dist
			if _is_valid_forage_pos(cx, cz, placed_xz, false, true):
				slots.append(_make_slot(
					"mushroom_%d" % slots.size(),
					&"forest_mushroom",
					"Cogumelo da Mata",
					Vector2(cx, cz),
					rng.randf_range(0.0, TAU)
				))
				placed_xz.append(Vector2(cx, cz))
				break

	var guard: int = 0
	while slots.size() < MUSHROOM_RAIN_COUNT and guard < 240:
		guard += 1
		var cx: float = rng.randf_range(ValleyLayout.FENCE_MIN_X + 5.0, ValleyLayout.FENCE_MAX_X - 5.0)
		var cz: float = rng.randf_range(ValleyLayout.FENCE_MIN_Z + 5.0, ValleyLayout.FENCE_MAX_Z - 5.0)
		if _is_valid_forage_pos(cx, cz, placed_xz, false, true):
			slots.append(_make_slot(
				"mushroom_%d" % slots.size(),
				&"forest_mushroom",
				"Cogumelo da Mata",
				Vector2(cx, cz),
				rng.randf_range(0.0, TAU)
			))
			placed_xz.append(Vector2(cx, cz))
	return slots


func _plan_herb_slots(rng: RandomNumberGenerator, placed_xz: Array[Vector2]) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var layout: ValleyLayout = _world.layout
	var guard: int = 0
	while slots.size() < HERB_COUNT and guard < 360:
		guard += 1
		var cx: float = 0.0
		var cz: float = 0.0
		if guard % 2 == 0:
			var ang: float = rng.randf_range(0.0, TAU)
			var r: float = ValleyLayout.LAKE_RADIUS + rng.randf_range(2.2, 8.5)
			cx = ValleyLayout.LAKE_CENTER.x + cos(ang) * r
			cz = ValleyLayout.LAKE_CENTER.y + sin(ang) * r
		else:
			cz = rng.randf_range(ValleyLayout.FENCE_MIN_Z + 8.0, ValleyLayout.FENCE_MAX_Z - 8.0)
			var side: float = -1.0 if rng.randf() < 0.5 else 1.0
			cx = layout.river_center_x(cz) + side * rng.randf_range(6.4, 12.0)

		var wdist: float = layout.water_distance(cx, cz)
		if wdist < 1.6 or wdist > 11.5:
			continue
		if _is_valid_forage_pos(cx, cz, placed_xz, true, false):
			slots.append(_make_slot(
				"herb_%d" % slots.size(),
				&"wild_herb",
				"Ervas para Chá",
				Vector2(cx, cz),
				rng.randf_range(0.0, TAU)
			))
			placed_xz.append(Vector2(cx, cz))
	return slots


func _plan_berry_slots(rng: RandomNumberGenerator, placed_xz: Array[Vector2]) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var bush_anchors: Array[Vector2] = _collect_multimesh_anchors(
		_world.prop_scatter.bush_multimesh if _world.prop_scatter != null else null, rng
	)
	for b_pos: Vector2 in bush_anchors:
		if slots.size() >= BERRY_COUNT:
			break
		for _try: int in 4:
			var ang: float = rng.randf_range(0.0, TAU)
			var dist: float = rng.randf_range(1.0, 2.1)
			var cx: float = b_pos.x + cos(ang) * dist
			var cz: float = b_pos.y + sin(ang) * dist
			if _is_valid_forage_pos(cx, cz, placed_xz, false, false):
				slots.append(_make_slot(
					"berry_%d" % slots.size(),
					&"wild_berry",
					"Amoras Silvestres",
					Vector2(cx, cz),
					rng.randf_range(0.0, TAU)
				))
				placed_xz.append(Vector2(cx, cz))
				break

	var guard: int = 0
	while slots.size() < BERRY_COUNT and guard < 240:
		guard += 1
		var cx: float = rng.randf_range(ValleyLayout.FENCE_MIN_X + 6.0, ValleyLayout.FENCE_MAX_X - 6.0)
		var cz: float = rng.randf_range(ValleyLayout.FENCE_MIN_Z + 6.0, ValleyLayout.FENCE_MAX_Z - 6.0)
		if _is_valid_forage_pos(cx, cz, placed_xz, false, false):
			slots.append(_make_slot(
				"berry_%d" % slots.size(),
				&"wild_berry",
				"Amoras Silvestres",
				Vector2(cx, cz),
				rng.randf_range(0.0, TAU)
			))
			placed_xz.append(Vector2(cx, cz))
	return slots


func _plan_firewood_slots(rng: RandomNumberGenerator, placed_xz: Array[Vector2]) -> Array[Dictionary]:
	var slots: Array[Dictionary] = []
	var guard: int = 0
	while slots.size() < FIREWOOD_COUNT and guard < 360:
		guard += 1
		var cx: float = 0.0
		var cz: float = 0.0
		if slots.size() < 3:
			# Clareira da Mata Funda (fora do centro do lote 07)
			var ang: float = rng.randf_range(0.0, TAU)
			var dist: float = rng.randf_range(7.8, 22.0)
			cx = 66.0 + cos(ang) * dist
			cz = -14.0 + sin(ang) * dist
		else:
			# Bosque Oeste
			cx = rng.randf_range(ValleyLayout.FENCE_MIN_X + 6.0, -24.0)
			cz = rng.randf_range(ValleyLayout.FENCE_MIN_Z + 6.0, ValleyLayout.FENCE_MAX_Z - 14.0)

		if _is_valid_forage_pos(cx, cz, placed_xz, false, true):
			slots.append(_make_slot(
				"firewood_%d" % slots.size(),
				&"firewood",
				"Galhos Secos / Lenha",
				Vector2(cx, cz),
				rng.randf_range(0.0, TAU)
			))
			placed_xz.append(Vector2(cx, cz))
	return slots


func _is_valid_forage_pos(
	x: float, z: float, placed_xz: Array[Vector2], allow_sand: bool, prefer_forest: bool
) -> bool:
	var layout: ValleyLayout = _world.layout
	var terrain: TerrainGenerator = _world.terrain
	var mask: SurfaceMask = terrain.surface_mask
	if mask == null:
		return false
	if not layout.is_inside_fence(x, z, 3.2):
		return false
	if not mask.is_footprint_allowed_for_vegetation(x, z, 0.45, 0.85):
		return false

	var surf: int = mask.get_surface_at(x, z)
	if not allow_sand and surf == SurfaceMask.SurfaceType.SAND_BANK:
		return false
	if prefer_forest and surf != SurfaceMask.SurfaceType.FOREST_FLOOR and surf != SurfaceMask.SurfaceType.NATURAL_GRASS:
		return false

	if layout.is_under_bridge_span(x, z, -2.5, 5.0):
		return false
	if layout.is_inside_camp_lot(x, z, 0.8):
		return false
	if layout.village_rect_distance(x, z) <= 2.4:
		return false
	if layout.convivencia_rect_distance(x, z) <= 1.2:
		return false

	var hy: float = terrain.height_at(x, z)
	if hy <= ValleyLayout.WATER_Y + 0.30:
		return false
	if terrain.slope_at(x, z) > 0.45:
		return false

	var cand := Vector2(x, z)
	for existing: Vector2 in placed_xz:
		if cand.distance_to(existing) < 2.2:
			return false

	for spot: Dictionary in layout.scenic_spots:
		var sp: Vector2 = spot["pos"] as Vector2
		if cand.distance_to(sp) < 2.8:
			return false

	if _world.prop_scatter != null:
		for txf: Transform3D in _world.prop_scatter.tree_transforms:
			if Vector2(txf.origin.x, txf.origin.z).distance_to(cand) < 1.15:
				return false
		for rxf: Transform3D in _world.prop_scatter.rock_transforms:
			if Vector2(rxf.origin.x, rxf.origin.z).distance_to(cand) < 1.25:
				return false

	return true


func _collect_stump_and_log_anchors(rng: RandomNumberGenerator) -> Array[Vector2]:
	var anchors: Array[Vector2] = []
	if _world.prop_scatter != null:
		for mmi: MultiMeshInstance3D in [_world.prop_scatter.stump_multimesh, _world.prop_scatter.log_multimesh]:
			anchors.append_array(_collect_multimesh_anchors(mmi, rng))
	_shuffle_vec2(anchors, rng)
	return anchors


func _collect_multimesh_anchors(mmi: MultiMeshInstance3D, rng: RandomNumberGenerator) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if mmi == null or mmi.multimesh == null:
		return out
	var mm: MultiMesh = mmi.multimesh
	for i: int in mm.instance_count:
		var orig: Vector3 = mm.get_instance_transform(i).origin
		if _world.layout.is_inside_fence(orig.x, orig.z, 4.0):
			out.append(Vector2(orig.x, orig.z))
	_shuffle_vec2(out, rng)
	return out


func _shuffle_vec2(arr: Array[Vector2], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: Vector2 = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp


func _make_sub_rng(day: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (FORAGE_SEED * 104729) ^ (day * 2654435761) ^ (salt * 7919)
	var _warmup: int = rng.randi()
	return rng


func _make_slot(
	p_id: String, p_item_id: StringName, p_name: String, p_pos: Vector2, p_yaw: float
) -> Dictionary:
	return {
		"id": p_id,
		"item_id": p_item_id,
		"name": p_name,
		"pos": p_pos,
		"yaw": p_yaw,
		"qty": 1,
	}


func _resolve_inventory(actor: Node) -> Inventory:
	if actor is PlayerController:
		return (actor as PlayerController).inventory
	if _player != null:
		return _player.inventory
	return null
