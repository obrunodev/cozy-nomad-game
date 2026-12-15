class_name VisitorWaypoints
extends RefCounted
## Grafo leve de waypoints sobre as trilhas e ponte de ValleyLayout (zero NavigationServer3D bake).

var _nodes: Dictionary[StringName, Vector2] = {}
var _edges: Dictionary[StringName, Array] = {}


func _init(layout: ValleyLayout = null) -> void:
	build_from_layout(layout if layout != null else ValleyLayout.new())


func build_from_layout(layout: ValleyLayout) -> void:
	_nodes.clear()
	_edges.clear()

	# Nós principais sobre terreno seco, alameda, ponte (deck sólido) e trilhas
	_add_node(&"cantina", Vector2(-18.5, 55.0))
	_add_node(&"road_south", Vector2(-9.5, 42.0))
	_add_node(&"convivencia", Vector2(-13.5, 22.0))
	_add_node(&"firepit", Vector2(-18.5, 20.5))
	_add_node(&"redario", Vector2(-31.0, 30.5))
	_add_node(&"road_mid", Vector2(-6.0, 14.0))
	_add_node(&"ponte_do_riacho", Vector2(6.0, 13.0))
	_add_node(&"bridge_west", Vector2(9.0, ValleyLayout.BRIDGE_Z))
	_add_node(&"bridge_east", Vector2(35.0, ValleyLayout.BRIDGE_Z))
	_add_node(&"east_hub", Vector2(42.0, 6.0))
	_add_node(&"mirante_mid", Vector2(52.0, -8.0))
	_add_node(&"mirante_top", Vector2(56.0, -30.0))
	_add_node(&"mirante_da_serra", Vector2(61.5, -45.5))
	_add_node(&"prainha_mid", Vector2(50.0, 22.0))
	_add_node(&"prainha_do_riacho", Vector2(45.5, 45.0))
	_add_node(&"west_trail_1", Vector2(-40.0, 44.0))
	_add_node(&"west_trail_2", Vector2(-56.0, 20.0))
	_add_node(&"west_trail_3", Vector2(-60.0, -4.0))
	_add_node(&"west_trail_4", Vector2(-50.0, -34.0))
	_add_node(&"west_trail_5", Vector2(-26.0, -44.0))
	_add_node(&"west_trail_6", Vector2(-12.0, -24.0))
	_add_node(&"poco_da_nascente", Vector2(1.0, -53.0))

	# Lotes 01..07 (bordas seguras de abordagem)
	_add_node(&"lote_01", Vector2(-43.5, 25.0))
	_add_node(&"lote_02", Vector2(-67.5, -4.0))
	_add_node(&"lote_03", Vector2(-51.5, -46.5))
	_add_node(&"lote_04", Vector2(-18.5, -52.5))
	_add_node(&"lote_05", Vector2(-29.5, -14.0))
	_add_node(&"lote_06", Vector2(55.5, 28.0))
	_add_node(&"lote_07", Vector2(61.5, -14.0))

	# Conexões seguras (nunca cruzam o rio fora da ponte)
	_connect(&"cantina", &"road_south")
	_connect(&"cantina", &"west_trail_1")
	_connect(&"road_south", &"convivencia")
	_connect(&"convivencia", &"firepit")
	_connect(&"convivencia", &"redario")
	_connect(&"convivencia", &"road_mid")
	_connect(&"redario", &"lote_01")
	_connect(&"redario", &"west_trail_1")
	_connect(&"road_mid", &"ponte_do_riacho")
	_connect(&"road_mid", &"bridge_west")
	_connect(&"road_mid", &"west_trail_6")
	_connect(&"ponte_do_riacho", &"bridge_west")
	_connect(&"bridge_west", &"bridge_east")
	_connect(&"bridge_east", &"east_hub")
	_connect(&"east_hub", &"mirante_mid")
	_connect(&"east_hub", &"prainha_mid")
	_connect(&"mirante_mid", &"lote_07")
	_connect(&"mirante_mid", &"mirante_top")
	_connect(&"mirante_top", &"mirante_da_serra")
	_connect(&"prainha_mid", &"lote_06")
	_connect(&"prainha_mid", &"prainha_do_riacho")

	_connect(&"west_trail_1", &"lote_01")
	_connect(&"west_trail_1", &"west_trail_2")
	_connect(&"west_trail_2", &"lote_01")
	_connect(&"west_trail_2", &"west_trail_3")
	_connect(&"west_trail_3", &"lote_02")
	_connect(&"west_trail_3", &"west_trail_4")
	_connect(&"west_trail_4", &"lote_03")
	_connect(&"west_trail_4", &"west_trail_5")
	_connect(&"west_trail_5", &"lote_04")
	_connect(&"west_trail_5", &"west_trail_6")
	_connect(&"lote_04", &"poco_da_nascente")
	_connect(&"west_trail_6", &"lote_05")
	_connect(&"lote_05", &"convivencia")

	# Valida se algum lote extra mudou no layout
	if layout != null:
		for lot: Dictionary in layout.camp_lots:
			var lid: StringName = lot["id"] as StringName
			if not _nodes.has(lid):
				var pos2: Vector2 = lot["pos"] as Vector2
				_add_node(lid, pos2)
				_connect(lid, &"convivencia")


func get_node_pos(node_id: StringName) -> Vector2:
	return _nodes.get(node_id, Vector2(-18.5, 20.5))


func get_lot_hangout_xz(lot_id: StringName, layout: ValleyLayout = null) -> Vector2:
	if layout != null:
		for lot: Dictionary in layout.camp_lots:
			if (lot["id"] as StringName) == lot_id:
				var c: Vector2 = lot["pos"] as Vector2
				var yaw: float = float(lot["yaw"])
				var front_off: Vector3 = Basis(Vector3.UP, yaw) * Vector3(0.0, 0.0, -2.1)
				return c + Vector2(front_off.x, front_off.z)
	return get_node_pos(lot_id)


func get_morning_target_xz(spot_id: StringName, lot_id: StringName, slot_idx: int, layout: ValleyLayout) -> Vector2:
	match spot_id:
		&"cantina":
			return Vector2(-17.8 + float(slot_idx) * 1.3, 55.2)
		&"redario":
			return Vector2(-30.5, 29.0 + float(slot_idx) * 1.4)
		_:
			return get_lot_hangout_xz(lot_id, layout)


func get_poi_target_xz(poi_id: StringName, slot_idx: int) -> Vector2:
	var base: Vector2 = get_node_pos(poi_id)
	var ang: float = float(slot_idx) * 1.65
	var offset := Vector2(cos(ang) * 1.35, sin(ang) * 1.35)
	if poi_id == &"poco_da_nascente":
		offset = Vector2(-absf(offset.x) - 0.5, offset.y)
	elif poi_id == &"mirante_da_serra":
		offset = Vector2(-absf(offset.x) * 0.6, absf(offset.y) * 0.6)
	return base + offset


func get_firepit_stand_xz(slot_idx: int) -> Vector2:
	var fire_c := Vector2(-18.5, 20.5)
	var ang: float = float(slot_idx) * 1.45 + 0.3
	return fire_c + Vector2(cos(ang) * 2.15, sin(ang) * 2.15)


## Retorna caminho de waypoints XZ usando BFS sobre o grafo de trilhas e ponte.
func find_path(from_xz: Vector2, to_xz: Vector2) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if from_xz.distance_to(to_xz) <= 2.4:
		out.append(to_xz)
		return out

	var start_id: StringName = _nearest_node_id(from_xz)
	var goal_id: StringName = _nearest_node_id(to_xz)
	if start_id == goal_id:
		out.append(to_xz)
		return out

	var queue: Array[StringName] = [start_id]
	var came_from: Dictionary[StringName, StringName] = {start_id: &""}
	var found: bool = false

	while not queue.is_empty():
		var cur: StringName = queue.pop_front() as StringName
		if cur == goal_id:
			found = true
			break
		var neighbors: Array = _edges.get(cur, [])
		for n_var: Variant in neighbors:
			var nxt: StringName = n_var as StringName
			if not came_from.has(nxt):
				came_from[nxt] = cur
				queue.append(nxt)

	if found:
		var rev: Array[Vector2] = []
		var cur_step: StringName = goal_id
		while not cur_step.is_empty():
			rev.append(_nodes[cur_step])
			cur_step = came_from.get(cur_step, &"") as StringName
		rev.reverse()
		for pt: Vector2 in rev:
			if out.is_empty() or out[out.size() - 1].distance_to(pt) > 0.6:
				out.append(pt)

	if out.is_empty() or out[out.size() - 1].distance_to(to_xz) > 0.4:
		out.append(to_xz)
	return out


## Calcula posição e yaw exatos para montar a barraca de visitante apoiada no deck ou terreno do lote.
static func compute_lot_tent_transform(
	lot_dict: Dictionary, terrain: TerrainGenerator, space: PhysicsDirectSpaceState3D
) -> Dictionary:
	var c2: Vector2 = lot_dict["pos"] as Vector2
	var yaw: float = float(lot_dict.get("yaw", 0.0))
	var b := Basis(Vector3.UP, yaw)
	var tent_off: Vector3 = b * Vector3(0.0, 0.0, 0.45)
	var wx: float = c2.x + tent_off.x
	var wz: float = c2.y + tent_off.z
	var wy: float = terrain.height_at(wx, wz) if terrain != null else float(lot_dict.get("target_y", 6.0))
	if space != null:
		var q := PhysicsRayQueryParameters3D.create(
			Vector3(wx, wy + 4.0, wz),
			Vector3(wx, wy - 2.0, wz),
			PhysicsLayers.TERRAIN
		)
		var hit: Dictionary = space.intersect_ray(q)
		if not hit.is_empty():
			wy = maxf(wy, (hit["position"] as Vector3).y)
	return {
		"pos": Vector3(wx, wy, wz),
		"yaw": yaw,
	}


func _nearest_node_id(pos_xz: Vector2) -> StringName:
	var best_id: StringName = &"convivencia"
	var best_d2: float = 1e12
	for nid: StringName in _nodes.keys():
		var d2: float = pos_xz.distance_squared_to(_nodes[nid])
		if d2 < best_d2:
			best_d2 = d2
			best_id = nid
	return best_id


func _add_node(nid: StringName, pos_xz: Vector2) -> void:
	_nodes[nid] = pos_xz
	if not _edges.has(nid):
		var empty_adj: Array[StringName] = []
		_edges[nid] = empty_adj


func _connect(a: StringName, b: StringName) -> void:
	if not _nodes.has(a) or not _nodes.has(b):
		return
	var adj_a: Array = _edges[a]
	if not adj_a.has(b):
		adj_a.append(b)
	var adj_b: Array = _edges[b]
	if not adj_b.has(a):
		adj_b.append(a)
