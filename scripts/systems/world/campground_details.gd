class_name CampgroundDetails
extends Node3D
## Constrói os detalhes físicos do Camping Fase 1: cerca rústica de perímetro, lotes (decks/brita),
## mirante de madeira, placas de direção, balizadores iluminados, bordas de toras e pedras no riacho.

const DECK_HEIGHT: float = 0.16

var overlook_bench: RelaxSpot = null
var _built: bool = false


func build(terrain: TerrainGenerator, layout: ValleyLayout) -> void:
	if _built or terrain == null or layout == null:
		return
	_built = true

	_build_perimeter_fence(terrain)
	_build_camp_lots(terrain, layout)
	_build_overlook_deck(terrain)
	_build_road_edging_and_trail_steps(terrain, layout)
	_build_directional_signs_and_lamps(terrain)
	_build_creek_boulders(terrain, layout)


func _build_perimeter_fence(terrain: TerrainGenerator) -> void:
	var seg_len: float = 4.0
	var xforms: Array[Transform3D] = []
	var fence_body := StaticBody3D.new()
	fence_body.name = "PerimeterFenceCollision"
	fence_body.collision_layer = PhysicsLayers.WORLD_SOLID
	fence_body.collision_mask = 0
	add_child(fence_body)

	var min_x: float = ValleyLayout.FENCE_MIN_X
	var max_x: float = ValleyLayout.FENCE_MAX_X
	var min_z: float = ValleyLayout.FENCE_MIN_Z
	var max_z: float = ValleyLayout.FENCE_MAX_Z
	var gate_l: float = ValleyLayout.GATE_CENTER_X - ValleyLayout.GATE_HALF_WIDTH
	var gate_r: float = ValleyLayout.GATE_CENTER_X + ValleyLayout.GATE_HALF_WIDTH

	# Lado Norte (z = min_z) e Lado Sul (z = max_z, abrindo vão da Portaria)
	_append_fence_line(xforms, terrain, Vector2(min_x, min_z), Vector2(max_x, min_z), seg_len)
	_append_fence_line(xforms, terrain, Vector2(min_x, max_z), Vector2(gate_l, max_z), seg_len)
	_append_fence_line(xforms, terrain, Vector2(gate_r, max_z), Vector2(max_x, max_z), seg_len)
	# Lado Oeste (x = min_x) e Lado Leste (x = max_x), recuados 22 cm nos cantos para evitar mourão duplicado
	_append_fence_line(xforms, terrain, Vector2(min_x, min_z + 0.22), Vector2(min_x, max_z - 0.22), seg_len)
	_append_fence_line(xforms, terrain, Vector2(max_x, min_z + 0.22), Vector2(max_x, max_z - 0.22), seg_len)

	# Colliders contínuos sólidos acompanhando os 4 lados (altura generosa para bloquear escalada)
	var mid_x: float = (min_x + max_x) * 0.5
	var mid_z: float = (min_z + max_z) * 0.5
	_add_fence_wall_collider(fence_body, Vector3(mid_x, 8.0, min_z), Vector3(max_x - min_x + 1.0, 14.0, 0.5))
	_add_fence_wall_collider(fence_body, Vector3(min_x, 8.0, mid_z), Vector3(0.5, 14.0, max_z - min_z + 1.0))
	_add_fence_wall_collider(fence_body, Vector3(max_x, 8.0, mid_z), Vector3(0.5, 14.0, max_z - min_z + 1.0))
	# Sul dividido em 2 trechos + barreira física na cancela da portaria
	var south_l_w: float = gate_l - min_x
	_add_fence_wall_collider(fence_body, Vector3(min_x + south_l_w * 0.5, 8.0, max_z), Vector3(south_l_w, 14.0, 0.5))
	var south_r_w: float = max_x - gate_r
	_add_fence_wall_collider(fence_body, Vector3(gate_r + south_r_w * 0.5, 8.0, max_z), Vector3(south_r_w, 14.0, 0.5))
	_add_fence_wall_collider(fence_body, Vector3(ValleyLayout.GATE_CENTER_X, 7.5, max_z + 0.4), Vector3(ValleyLayout.GATE_HALF_WIDTH * 2.0 + 0.5, 6.0, 0.5))

	var mmi := MultiMeshInstance3D.new()
	mmi.name = "PerimeterFence"
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = PropMeshes.get_fence_segment_mesh(seg_len)
	mm.instance_count = xforms.size()
	for i: int in xforms.size():
		mm.set_instance_transform(i, xforms[i])
	mmi.multimesh = mm
	mmi.visibility_range_end = 220.0
	add_child(mmi)


func _append_fence_line(
	xforms: Array[Transform3D], terrain: TerrainGenerator, a: Vector2, b: Vector2, seg_len: float
) -> void:
	var dist: float = a.distance_to(b)
	var steps: int = maxi(1, int(roundf(dist / seg_len)))
	var dir: Vector2 = (b - a).normalized()
	var yaw: float = atan2(-dir.y, dir.x)
	for i: int in steps:
		var t: float = (float(i) + 0.5) / float(steps)
		var p: Vector2 = a.lerp(b, t)
		var y: float = maxf(terrain.height_at(p.x, p.y), ValleyLayout.WATER_Y + 0.15)
		var sc_x: float = (dist / float(steps)) / seg_len
		xforms.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc_x, 1.0, 1.0)), Vector3(p.x, y, p.y)))


func _add_fence_wall_collider(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	body.add_child(col)


func _build_camp_lots(terrain: TerrainGenerator, layout: ValleyLayout) -> void:
	var lots_root := Node3D.new()
	lots_root.name = "CampLots"
	add_child(lots_root)

	var mat_deck: StandardMaterial3D = WorldMaterials.get_solid_material(&"lot_deck", Color(0.54, 0.39, 0.25), 0.90)
	var mat_beam: StandardMaterial3D = WorldMaterials.get_solid_material(&"lot_beam", Color(0.36, 0.25, 0.16), 0.92)
	var mat_table: StandardMaterial3D = WorldMaterials.get_solid_material(&"lot_table", Color(0.48, 0.34, 0.21), 0.90)
	var mat_bulb: StandardMaterial3D = _make_warm_bulb_mat()

	var deck_body := StaticBody3D.new()
	deck_body.name = "CampDeckTerrain"
	deck_body.collision_layer = PhysicsLayers.TERRAIN
	deck_body.collision_mask = 0
	lots_root.add_child(deck_body)

	var props_body := StaticBody3D.new()
	props_body.name = "CampLotPropsSolid"
	props_body.collision_layer = PhysicsLayers.WORLD_SOLID
	props_body.collision_mask = 0
	lots_root.add_child(props_body)

	for i: int in layout.camp_lots.size():
		var lot: Dictionary = layout.camp_lots[i]
		var lpos: Vector2 = lot["pos"]
		var ly: float = terrain.height_at(lpos.x, lpos.y)
		var yaw: float = float(lot["yaw"])
		var style: StringName = lot["style"]
		var lot_num: String = "Lote %02d" % (i + 1)

		var lot_node := Node3D.new()
		lot_node.name = "CampLot_%02d" % (i + 1)
		lot_node.position = Vector3(lpos.x, ly, lpos.y)
		lot_node.rotation = Vector3(0.0, yaw, 0.0)
		lots_root.add_child(lot_node)

		if style == &"deck":
			# Deck de madeira elevado (5.6 x 5.0 m, topo exato em y = +DECK_HEIGHT, tábuas visíveis e saia no solo)
			var deck_size := Vector3(5.6, DECK_HEIGHT + 0.36, 5.0)
			var deck_center := Vector3(0.0, DECK_HEIGHT - deck_size.y * 0.5, 0.0)
			_add_visual_box(lot_node, deck_center, deck_size, mat_deck)
			# Frisos sutis de tábuas de madeira embutidos no deck (+8 mm acima do topo, zero cintilação)
			var mat_seam: StandardMaterial3D = WorldMaterials.get_solid_material(&"lot_seam", Color(0.32, 0.22, 0.14), 0.94)
			for p_i: int in 9:
				var pz: float = lerpf(-2.15, 2.15, float(p_i) / 8.0)
				_add_visual_box(lot_node, Vector3(0.0, DECK_HEIGHT - 0.001, pz), Vector3(5.52, 0.018, 0.045), mat_seam)
			# Moldura lateral escura fora do perímetro e 1.2 cm abaixo do topo (zero coplanaridade nas bordas e cantos)
			_add_visual_box(lot_node, Vector3(0.0, DECK_HEIGHT - 0.082, -2.55), Vector3(5.80, 0.14, 0.10), mat_beam)
			_add_visual_box(lot_node, Vector3(0.0, DECK_HEIGHT - 0.082, 2.55), Vector3(5.80, 0.14, 0.10), mat_beam)
			_add_visual_box(lot_node, Vector3(-2.85, DECK_HEIGHT - 0.082, 0.0), Vector3(0.10, 0.14, 5.00), mat_beam)
			_add_visual_box(lot_node, Vector3(2.85, DECK_HEIGHT - 0.082, 0.0), Vector3(0.10, 0.14, 5.00), mat_beam)
			# Collider na camada TERRAIN para jogador, bike, barraca e fogareiro apoiarem no topo
			var col := CollisionShape3D.new()
			var shape := BoxShape3D.new()
			shape.size = deck_size
			col.shape = shape
			col.transform = Transform3D(Basis(Vector3.UP, yaw), Vector3(lpos.x, ly, lpos.y) + Basis(Vector3.UP, yaw) * deck_center)
			deck_body.add_child(col)
		elif style == &"gravel":
			# Piquete de brita emoldurado por 3 toras baixas encaixadas sem sobrepor cantos
			var log_specs: Array[Array] = [
				[Vector3(0.0, 0.09, 2.9), Vector3(5.58, 0.22, 0.22)],
				[Vector3(-2.9, 0.09, 0.0), Vector3(0.22, 0.22, 5.8)],
				[Vector3(2.9, 0.09, 0.0), Vector3(0.22, 0.22, 5.8)],
			]
			for sp: Array in log_specs:
				_add_visual_box(lot_node, sp[0] as Vector3, sp[1] as Vector3, mat_beam)

		# Mesinha de piquenique rústica posicionada na lateral (+X) deixando o centro livre para barraca/fogueira
		if style != &"clearing":
			_add_picnic_table(lot_node, props_body, Vector3(lpos.x, ly, lpos.y), yaw, Vector3(4.1, 0.0, 0.6), mat_table, mat_beam)

		# Poste numerado do lote com balizador quente (-X, -Z)
		var post_local := Vector3(-3.3, 0.0, -2.9)
		_add_lot_bollard(lot_node, props_body, Vector3(lpos.x, ly, lpos.y), yaw, post_local, lot_num, mat_beam, mat_bulb)


func _add_picnic_table(
	parent: Node3D,
	solid_body: StaticBody3D,
	lot_origin: Vector3,
	lot_yaw: float,
	local_pos: Vector3,
	mat_top: StandardMaterial3D,
	mat_leg: StandardMaterial3D
) -> void:
	var table := Node3D.new()
	table.position = local_pos
	parent.add_child(table)
	_add_visual_box(table, Vector3(0.0, 0.74, 0.0), Vector3(1.65, 0.09, 0.85), mat_top)
	_add_visual_box(table, Vector3(0.0, 0.44, -0.64), Vector3(1.60, 0.07, 0.30), mat_top)
	_add_visual_box(table, Vector3(0.0, 0.44, 0.64), Vector3(1.60, 0.07, 0.30), mat_top)
	for sx: float in [-0.60, 0.60]:
		_add_visual_box(table, Vector3(sx, 0.36, 0.0), Vector3(0.11, 0.72, 1.35), mat_leg)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.70, 0.82, 1.55)
	col.shape = shape
	var b := Basis(Vector3.UP, lot_yaw)
	col.transform = Transform3D(b, lot_origin + b * (local_pos + Vector3(0.0, 0.41, 0.0)))
	solid_body.add_child(col)


func _add_lot_bollard(
	parent: Node3D,
	solid_body: StaticBody3D,
	lot_origin: Vector3,
	lot_yaw: float,
	local_pos: Vector3,
	label_text: String,
	mat_wood: StandardMaterial3D,
	mat_bulb: StandardMaterial3D
) -> void:
	var p := Node3D.new()
	p.position = local_pos
	parent.add_child(p)
	_add_visual_box(p, Vector3(0.0, 0.56, 0.0), Vector3(0.18, 1.12, 0.18), mat_wood)
	_add_visual_box(p, Vector3(0.0, 0.86, -0.09), Vector3(0.62, 0.24, 0.06), mat_wood)
	_add_visual_box(p, Vector3(0.0, 1.18, 0.0), Vector3(0.24, 0.16, 0.24), mat_bulb)
	_add_visual_box(p, Vector3(0.0, 1.285, 0.0), Vector3(0.32, 0.06, 0.32), mat_wood)

	var lbl := Label3D.new()
	lbl.text = label_text
	lbl.position = Vector3(0.0, 0.86, -0.15)
	lbl.rotation = Vector3(0.0, PI, 0.0)
	lbl.pixel_size = 0.0032
	lbl.font_size = 34
	lbl.outline_size = 8
	lbl.modulate = Color(1.0, 0.95, 0.82)
	lbl.outline_modulate = Color(0.15, 0.10, 0.06)
	p.add_child(lbl)

	var light := OmniLight3D.new()
	light.position = Vector3(0.0, 1.16, 0.0)
	light.light_color = Color(1.0, 0.80, 0.48)
	light.light_energy = 1.05
	light.omni_range = 8.5
	light.distance_fade_enabled = true
	light.distance_fade_begin = 28.0
	light.shadow_enabled = false
	p.add_child(light)

	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(0.26, 1.32, 0.26)
	col.shape = shape
	var b := Basis(Vector3.UP, lot_yaw)
	col.transform = Transform3D(b, lot_origin + b * (local_pos + Vector3(0.0, 0.66, 0.0)))
	solid_body.add_child(col)


func _build_overlook_deck(terrain: TerrainGenerator) -> void:
	# Posicionado no platô plano a Noroeste da chegada da trilha, sem obstruir a rampa final
	var opos: Vector2 = ValleyLayout.OVERLOOK_POS + Vector2(-4.8, -3.4)
	var oy: float = terrain.height_at(opos.x, opos.y)
	var yaw: float = deg_to_rad(56.0) # voltado para Oeste-Sudoeste olhando o poço, ponte e camping!

	var deck_root := Node3D.new()
	deck_root.name = "OverlookWoodenDeck"
	deck_root.position = Vector3(opos.x, oy, opos.y)
	deck_root.rotation = Vector3(0.0, yaw, 0.0)
	add_child(deck_root)

	var mat_deck: StandardMaterial3D = WorldMaterials.get_solid_material(&"lot_deck", Color(0.54, 0.39, 0.25), 0.90)
	var mat_post: StandardMaterial3D = WorldMaterials.get_solid_material(&"lot_beam", Color(0.36, 0.25, 0.16), 0.92)
	var deck_body := StaticBody3D.new()
	deck_body.collision_layer = PhysicsLayers.TERRAIN
	deck_body.collision_mask = 0
	deck_root.add_child(deck_body)

	var rail_body := StaticBody3D.new()
	rail_body.collision_layer = PhysicsLayers.WORLD_SOLID
	rail_body.collision_mask = 0
	deck_root.add_child(rail_body)

	# Plataforma elevada com base descendo na encosta
	_add_solid_part(deck_root, deck_body, Vector3(0.0, -0.32, 0.0), Vector3(6.8, 0.96, 4.8), mat_deck)
	# Guarda-corpo vazado (mourões + travessas) preservando colisão sólida sem tapar a vista panorâmica
	_add_rail_collider(rail_body, Vector3(0.0, 0.63, -2.30), Vector3(6.76, 0.98, 0.18))
	_add_rail_collider(rail_body, Vector3(-3.29, 0.63, 0.085), Vector3(0.18, 0.98, 4.59))
	_add_rail_collider(rail_body, Vector3(3.29, 0.63, 0.085), Vector3(0.18, 0.98, 4.59))
	for rx: float in [-3.28, -1.10, 1.10, 3.28]:
		_add_visual_box(deck_root, Vector3(rx, 0.62, -2.30), Vector3(0.16, 0.96, 0.16), mat_post)
	for rz: float in [-0.70, 0.85, 2.30]:
		_add_visual_box(deck_root, Vector3(-3.28, 0.62, rz), Vector3(0.16, 0.96, 0.16), mat_post)
		_add_visual_box(deck_root, Vector3(3.28, 0.62, rz), Vector3(0.16, 0.96, 0.16), mat_post)
	_add_visual_box(deck_root, Vector3(0.0, 1.06, -2.30), Vector3(6.74, 0.10, 0.14), mat_post)
	_add_visual_box(deck_root, Vector3(0.0, 0.62, -2.30), Vector3(6.58, 0.08, 0.10), mat_post)
	_add_visual_box(deck_root, Vector3(-3.28, 1.06, 0.0), Vector3(0.14, 0.10, 4.44), mat_post)
	_add_visual_box(deck_root, Vector3(3.28, 1.06, 0.0), Vector3(0.14, 0.10, 4.44), mat_post)
	# Banco de contemplação voltado para a vista (RelaxSpot reutilizável)
	overlook_bench = RelaxSpot.new()
	overlook_bench.name = "OverlookBench"
	overlook_bench.position = Vector3(0.0, 0.16, 0.8)
	overlook_bench.interact_offset = Vector3(0.0, 0.42, 0.0)
	deck_root.add_child(overlook_bench)
	_add_visual_box(overlook_bench, Vector3(0.0, 0.26, 0.0), Vector3(2.6, 0.46, 0.65), mat_deck)
	overlook_bench.configure(&"bench", "[E] Sentar no Banco do Mirante", 8.0, 0.0, false, Vector3(0.0, 0.49, 0.0), 0.0, Vector3(0.0, 0.05, -0.78))
	var bench_body := StaticBody3D.new()
	bench_body.name = "OverlookBenchCollision"
	bench_body.collision_layer = PhysicsLayers.PROPS_LOW
	bench_body.collision_mask = 0
	var bcol := CollisionShape3D.new()
	var bshape := BoxShape3D.new()
	bshape.size = Vector3(2.6, 0.46, 0.65)
	bcol.shape = bshape
	bcol.position = Vector3(0.0, 0.23, 0.0)
	bench_body.add_child(bcol)
	overlook_bench.add_child(bench_body)
	overlook_bench.solid_body = bench_body


func _build_road_edging_and_trail_steps(terrain: TerrainGenerator, layout: ValleyLayout) -> void:
	var log_xforms: Array[Transform3D] = []
	# Toras baixas de acabamento nas bordas da alameda principal de cascalho (trecho dentro do camping)
	var pts: PackedVector2Array = layout.main_road_points
	for i: int in range(2, pts.size() - 2, 2):
		var p: Vector2 = pts[i]
		if not layout.is_inside_fence(p.x, p.y, 1.0):
			continue
		if layout.is_under_bridge_span(p.x, p.y, -2.0, 4.0):
			continue
		if layout.village_rect_distance(p.x, p.y) < 1.5:
			continue
		var nxt: Vector2 = pts[i + 1]
		var dir: Vector2 = (nxt - p).normalized()
		var perp := Vector2(-dir.y, dir.x)
		var yaw: float = atan2(-dir.y, dir.x)
		for side: float in [-1.0, 1.0]:
			var ep: Vector2 = p + perp * (side * (ValleyLayout.MAIN_ROAD_HALF_WIDTH + 0.35))
			if layout.water_distance(ep.x, ep.y) < 2.0:
				continue
			var ey: float = terrain.height_at(ep.x, ep.y)
			log_xforms.append(Transform3D(Basis(Vector3.UP, yaw), Vector3(ep.x, ey - 0.03, ep.y)))

	# Degraus de tora sutis nas encostas da Trilha do Mirante (trilha índice 1)
	if layout.dirt_roads.size() > 1:
		var ov_pts: PackedVector2Array = layout.dirt_roads[1]
		for i: int in range(6, ov_pts.size() - 3, 2):
			var p: Vector2 = ov_pts[i]
			var nxt: Vector2 = ov_pts[i + 1]
			var dir: Vector2 = (nxt - p).normalized()
			var yaw: float = atan2(-dir.y, dir.x) + PI * 0.5
			var py: float = terrain.height_at(p.x, p.y)
			# Embutido quase rente ao chão para leitura visual nítida sem travar a bicicleta
			log_xforms.append(Transform3D(
				Basis(Vector3.UP, yaw).scaled(Vector3(1.15, 0.35, 0.90)),
				Vector3(p.x, py - 0.015, p.y)
			))

	if not log_xforms.is_empty():
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "RoadBorderLogs"
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = PropMeshes.get_border_log_mesh()
		mm.instance_count = log_xforms.size()
		for i: int in log_xforms.size():
			mm.set_instance_transform(i, log_xforms[i])
		mmi.multimesh = mm
		mmi.visibility_range_end = 140.0
		add_child(mmi)


func _build_directional_signs_and_lamps(terrain: TerrainGenerator) -> void:
	var mat_wood: StandardMaterial3D = WorldMaterials.get_solid_material(&"lot_beam", Color(0.36, 0.25, 0.16), 0.92)
	var mat_board: StandardMaterial3D = WorldMaterials.get_solid_material(&"sign_board", Color(0.62, 0.47, 0.29), 0.88)
	var mat_bulb: StandardMaterial3D = _make_warm_bulb_mat()

	var signs: Array[Dictionary] = [
		{"pos": Vector2(-5.5, 42.0), "yaw": PI, "text": "← Lotes · Redário\nPonte · Riacho ↑"},
		{"pos": Vector2(-3.0, 12.0), "yaw": PI - 0.5, "text": "Ponte · Mirante →\n← Bosque dos Pinheiros"},
		{"pos": Vector2(41.0, 10.0), "yaw": -PI * 0.5, "text": "↑ Mirante da Serra\nPrainha do Riacho ↓"},
	]
	for sd: Dictionary in signs:
		var sp: Vector2 = sd["pos"]
		var sy: float = terrain.height_at(sp.x, sp.y)
		var post := Node3D.new()
		post.position = Vector3(sp.x, sy, sp.y)
		post.rotation = Vector3(0.0, float(sd["yaw"]), 0.0)
		add_child(post)
		_add_visual_box(post, Vector3(0.0, 1.10, 0.0), Vector3(0.16, 2.20, 0.16), mat_wood)
		_add_visual_box(post, Vector3(0.0, 1.72, 0.0), Vector3(1.85, 0.62, 0.08), mat_board)
		var lbl := Label3D.new()
		lbl.text = String(sd["text"])
		lbl.position = Vector3(0.0, 1.72, -0.10)
		lbl.rotation = Vector3(0.0, PI, 0.0)
		lbl.pixel_size = 0.0036
		lbl.font_size = 32
		lbl.outline_size = 8
		lbl.modulate = Color(1.0, 0.96, 0.86)
		lbl.outline_modulate = Color(0.14, 0.09, 0.06)
		post.add_child(lbl)

	# Postes baixos de balizamento quente ao longo da alameda e curvas do bosque
	var lamp_pts: Array[Vector2] = [
		Vector2(-6.0, 68.0),
		Vector2(-14.0, 38.0),
		Vector2(-11.0, 24.0),
		Vector2(-3.5, 2.5),
		Vector2(-46.0, 40.0),
		Vector2(-56.0, 8.0),
		Vector2(-38.0, -40.0),
		Vector2(44.0, 2.0),
		Vector2(52.0, -24.0),
	]
	for lp: Vector2 in lamp_pts:
		var ly: float = terrain.height_at(lp.x, lp.y)
		var lamp := Node3D.new()
		lamp.position = Vector3(lp.x, ly, lp.y)
		add_child(lamp)
		_add_visual_box(lamp, Vector3(0.0, 1.25, 0.0), Vector3(0.14, 2.50, 0.14), mat_wood)
		_add_visual_box(lamp, Vector3(0.0, 2.58, 0.0), Vector3(0.28, 0.24, 0.28), mat_bulb)
		_add_visual_box(lamp, Vector3(0.0, 2.73, 0.0), Vector3(0.40, 0.08, 0.40), mat_wood)
		var light := OmniLight3D.new()
		light.position = Vector3(0.0, 2.48, 0.0)
		light.light_color = Color(1.0, 0.80, 0.50)
		light.light_energy = 1.25
		light.omni_range = 11.5
		light.distance_fade_enabled = true
		light.distance_fade_begin = 32.0
		light.shadow_enabled = false
		lamp.add_child(light)


func _build_creek_boulders(terrain: TerrainGenerator, layout: ValleyLayout) -> void:
	# Pedras estilizadas semi-submersas nas beiradas rasas do Riacho das Pedras (dão charme visual ao curso d'água)
	var rng := RandomNumberGenerator.new()
	rng.seed = 445566
	var xforms: Array[Transform3D] = []
	for _i: int in 140:
		var rz: float = rng.randf_range(ValleyLayout.FENCE_MIN_Z + 2.0, ValleyLayout.FENCE_MAX_Z - 2.0)
		if absf(rz - ValleyLayout.BRIDGE_Z) < 6.0:
			continue
		var rcx: float = layout.river_center_x(rz)
		var side: float = -1.0 if rng.randf() < 0.5 else 1.0
		var rx: float = rcx + side * rng.randf_range(3.8, 6.2)
		var ry: float = terrain.height_at(rx, rz)
		if ry > ValleyLayout.WATER_Y + 0.55 or ry < ValleyLayout.RIVER_BED_Y + 0.1:
			continue
		var s: float = rng.randf_range(0.55, 1.35)
		xforms.append(Transform3D(
			Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(s, s * 0.72, s)),
			Vector3(rx, ry - 0.08, rz)
		))
		if xforms.size() >= 48:
			break

	if not xforms.is_empty():
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "CreekBoulders"
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = PropMeshes.get_rock_mesh()
		mm.instance_count = xforms.size()
		for i: int in xforms.size():
			mm.set_instance_transform(i, xforms[i])
		mmi.multimesh = mm
		mmi.visibility_range_end = 160.0
		add_child(mmi)


func _add_solid_part(
	parent: Node3D, body: StaticBody3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D
) -> void:
	_add_visual_box(parent, pos, size, mat)
	_add_rail_collider(body, pos, size)


func _add_rail_collider(body: StaticBody3D, pos: Vector3, size: Vector3) -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	col.shape = shape
	col.position = pos
	body.add_child(col)


func _add_visual_box(parent: Node3D, pos: Vector3, size: Vector3, mat: StandardMaterial3D) -> void:
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)


func _make_warm_bulb_mat() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.92, 0.68)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.80, 0.44)
	mat.emission_energy_multiplier = 1.65
	mat.roughness = 0.25
	return mat
