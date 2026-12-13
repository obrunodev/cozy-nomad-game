extends TestRunner
## Valida invariantes geométricos, físicos e visuais do Vale 1 km x 1 km (--map-test).

const VALLEY_WORLD_SCENE: PackedScene = preload("res://scenes/world/valley_world.tscn")
const MAX_VISUAL_COLLISION_DELTA: float = 0.05
const MAX_ROAD_SLOPE: float = 0.12

var _world: ValleyWorld = null
var _cam: Camera3D = null


func run() -> void:
	var inst: Node = VALLEY_WORLD_SCENE.instantiate()
	_world = inst as ValleyWorld
	main.add_child(_world)

	_cam = Camera3D.new()
	_cam.name = "MapTestCamera"
	_cam.far = 1400.0
	_cam.fov = 62.0
	main.add_child(_cam)
	_cam.current = true

	await wait_physics_frames(3)
	await wait_frames(2)

	_check_surface_mask_and_vegetation()
	_check_roads_alignment_and_grade()
	_check_bridge_solid_and_deck()
	_check_village_and_scenic_spots()
	_check_village_services_and_economy()
	_check_water_bed_depth()

	await _capture_inspection_shots()
	finish()


func _check_surface_mask_and_vegetation() -> void:
	var mask: SurfaceMask = _world.get_surface_mask()
	check(mask != null, "SurfaceMask gerada em RAM")
	if mask == null:
		return

	var scatter: PropScatter = _world.prop_scatter
	var mms: Array[MultiMeshInstance3D] = scatter.get_all_multimeshes()
	check(mms.size() == 4, "4 camadas de MultiMeshInstance3D geradas (obtido %d)" % mms.size())

	var total_instances: int = 0
	var prohibited_hits: int = 0
	var under_bridge_hits: int = 0
	var first_bad_desc: String = ""

	for mmi: MultiMeshInstance3D in mms:
		var mm: MultiMesh = mmi.multimesh
		var count: int = mm.instance_count
		total_instances += count
		for i: int in count:
			var pos: Vector3 = mm.get_instance_transform(i).origin
			var surf: int = mask.get_surface_at(pos.x, pos.z)
			if mask.is_prohibited_for_vegetation(surf):
				prohibited_hits += 1
				if first_bad_desc.is_empty():
					first_bad_desc = "%s[%d] em (%.1f, %.1f) sobre tipo=%d" % [mmi.name, i, pos.x, pos.z, surf]
			if _world.layout.is_under_bridge_span(pos.x, pos.z, -2.0, 4.0):
				under_bridge_hits += 1

	check(total_instances >= 3000, "Vegetação/props populados no vale (obtido %d)" % total_instances)
	check(
		prohibited_hits == 0,
		"Zero vegetação em células proibidas da SurfaceMask (violações=%d; primeira: %s)" % [
			prohibited_hits, first_bad_desc
		]
	)
	check(
		under_bridge_hits == 0,
		"Zero vegetação sob ou colidindo com o vão da ponte (violações=%d)" % under_bridge_hits
	)


func _check_roads_alignment_and_grade() -> void:
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	_validate_road_polyline(space, "Estrada Principal", _world.layout.main_road_points, true)
	for i: int in _world.layout.dirt_roads.size():
		_validate_road_polyline(space, "Ramal Terra %d" % (i + 1), _world.layout.dirt_roads[i], false)


func _validate_road_polyline(
	space: PhysicsDirectSpaceState3D, label: String, pts: PackedVector2Array, is_main: bool
) -> void:
	var max_delta: float = 0.0
	var max_grade: float = 0.0
	var miss_count: int = 0
	var worst_grade_pos := Vector2.ZERO
	var worst_delta_pos := Vector2.ZERO
	var worst_delta_detail: String = ""
	var prev_hit := Vector3.ZERO
	var has_prev: bool = false

	for i: int in pts.size():
		var p: Vector2 = pts[i]
		if is_main and _world.layout.is_under_bridge_span(p.x, p.y, 1.0, 2.0):
			has_prev = false
			continue
		var expected_y: float = _world.height_at(p.x, p.y)
		var hit: Dictionary = _raycast_down(space, p.x, p.y, PhysicsLayers.TERRAIN)
		if hit.is_empty():
			miss_count += 1
			has_prev = false
			continue
		var hit_pos: Vector3 = hit["position"]
		var dy: float = absf(hit_pos.y - expected_y)
		if dy > max_delta:
			max_delta = dy
			worst_delta_pos = p
			var col_obj: Variant = hit.get("collider", null)
			var col_name: String = String(col_obj.name) if col_obj is Node else str(col_obj)
			worst_delta_detail = "hit_y=%.4f exp_y=%.4f col=%s" % [hit_pos.y, expected_y, col_name]

		if has_prev:
			var horiz: float = Vector2(hit_pos.x - prev_hit.x, hit_pos.z - prev_hit.z).length()
			if horiz > 0.5:
				var grade: float = absf(hit_pos.y - prev_hit.y) / horiz
				if grade > max_grade:
					max_grade = grade
					worst_grade_pos = p
		prev_hit = hit_pos
		has_prev = true

	check(miss_count == 0, "%s: 100%% dos raycasts acertam camada terrain (falhas=%d)" % [label, miss_count])
	check(
		max_delta <= MAX_VISUAL_COLLISION_DELTA,
		"%s: delta visual vs colisão <= %.2f m (max=%.4f m em (%.1f, %.1f); %s)" % [
			label, MAX_VISUAL_COLLISION_DELTA, max_delta, worst_delta_pos.x, worst_delta_pos.y, worst_delta_detail
		]
	)
	check(
		max_grade <= MAX_ROAD_SLOPE,
		"%s: inclinação longitudinal <= %.0f%% (max=%.2f%% em (%.1f, %.1f))" % [
			label, MAX_ROAD_SLOPE * 100.0, max_grade * 100.0, worst_grade_pos.x, worst_grade_pos.y
		]
	)


func _check_bridge_solid_and_deck() -> void:
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	var deck_y: float = ValleyLayout.BRIDGE_DECK_Y
	var bz: float = ValleyLayout.BRIDGE_Z
	var deck_misses: int = 0
	var max_deck_err: float = 0.0
	var rail_misses: int = 0
	var rail_tests: int = 0

	var steps: int = 18
	for i: int in (steps + 1):
		var t: float = float(i) / float(steps)
		var x: float = lerpf(ValleyLayout.BRIDGE_WEST_X, ValleyLayout.BRIDGE_EAST_X, t)
		var hit: Dictionary = _raycast_down(space, x, bz, PhysicsLayers.TERRAIN)
		if hit.is_empty():
			deck_misses += 1
		else:
			var hpos: Vector3 = hit["position"]
			max_deck_err = maxf(max_deck_err, absf(hpos.y - deck_y))

		# Testa guarda-corpos esquerdo e direito de dentro para fora (camada world_solid)
		if i > 0 and i < steps:
			for side: float in [-1.0, 1.0]:
				rail_tests += 1
				var from_p := Vector3(x, deck_y + 0.55, bz)
				var to_p := Vector3(x, deck_y + 0.55, bz + side * (ValleyLayout.BRIDGE_WIDTH * 0.5 + 1.5))
				var q := PhysicsRayQueryParameters3D.create(from_p, to_p, PhysicsLayers.WORLD_SOLID)
				var rhit: Dictionary = space.intersect_ray(q)
				if rhit.is_empty():
					rail_misses += 1

	check(deck_misses == 0, "Ponte: 100%% das amostras sobre o tabuleiro acertam terrain (falhas=%d)" % deck_misses)
	check(
		max_deck_err <= 0.03,
		"Ponte: altura do tabuleiro alinhada a BRIDGE_DECK_Y (erro max=%.4f m)" % max_deck_err
	)
	check(
		rail_misses == 0 and rail_tests > 0,
		"Ponte: guarda-corpos 100%% sólidos de dentro para fora (falhas=%d/%d)" % [rail_misses, rail_tests]
	)

	# Cabeceiras alinhadas sem degrau (dy <= 0.05 m)
	for ab_x: float in [ValleyLayout.BRIDGE_WEST_X - 1.5, ValleyLayout.BRIDGE_EAST_X + 1.5]:
		var hit_ab: Dictionary = _raycast_down(space, ab_x, bz, PhysicsLayers.TERRAIN)
		check(not hit_ab.is_empty(), "Cabeceira da ponte em x=%.1f possui chão sólido" % ab_x)
		if not hit_ab.is_empty():
			var hp: Vector3 = hit_ab["position"]
			check_near(hp.y, deck_y, 0.05, "Cabeceira da ponte em x=%.1f alinhada ao tabuleiro" % ab_x)


func _check_village_and_scenic_spots() -> void:
	var vc: Vector2 = ValleyLayout.VILLAGE_CENTER
	var max_v_err: float = 0.0
	for dx: float in [-40.0, 0.0, 40.0]:
		for dz: float in [-30.0, 0.0, 30.0]:
			var hy: float = _world.height_at(vc.x + dx, vc.y + dz)
			max_v_err = maxf(max_v_err, absf(hy - ValleyLayout.VILLAGE_Y))
	check(max_v_err <= 0.08, "Platô do vilarejo nivelado em %.1f m (erro max=%.4f m)" % [ValleyLayout.VILLAGE_Y, max_v_err])

	check(_world.scenic_nodes.size() == 5, "5 pontos cênicos instanciados (obtido %d)" % _world.scenic_nodes.size())
	for spot: ScenicSpot in _world.scenic_nodes:
		check(not spot.spot_id.is_empty(), "Ponto cênico possui spot_id")
		check(not spot.tags.is_empty(), "Ponto cênico %s possui tags" % String(spot.spot_id))
		var ground_y: float = _world.height_at(spot.position.x, spot.position.z)
		check_near(spot.position.y, ground_y, 0.05, "Ponto cênico %s apoiado no chão" % String(spot.spot_id))


func _check_village_services_and_economy() -> void:
	check(_world.village != null, "VillageDistrict instanciado no platô do vilarejo")
	if _world.village == null:
		return
	for sid: StringName in [&"shop", &"job_board", &"fuel_pump", &"car_dealer", &"wifi_plaza"]:
		check(_world.village.stations.has(sid), "Estação do vilarejo presente: %s" % String(sid))

	# Cobertura de sinal: forte no vilarejo e no mirante; sem rede na floresta profunda
	check(
		SignalCoverage.has_signal_at(Vector3(ValleyLayout.VILLAGE_CENTER.x, 9.0, ValleyLayout.VILLAGE_CENTER.y)),
		"Sinal de internet forte no vilarejo"
	)
	check(SignalCoverage.has_signal_at(Vector3(315.0, 17.5, -275.0)), "Sinal de internet forte no Mirante do Pinhal")
	check(not SignalCoverage.has_signal_at(Vector3(-315.0, 10.5, 295.0)), "Sem sinal na Clareira dos Pinheiros")

	# Fluxo econômico: bico Tier 0 -> dinheiro -> compra na mercearia -> carro bloqueado até atingir preço
	var needs := NeedsSimulator.new()
	var inv := Inventory.new()
	inv.setup_starter_pack()
	var board := JobBoard.new()
	var shop := ShopSystem.new()

	check(not board.accept_job(&"job_overlook_cargo", 0), "Bico Tier 1 bloqueado sem 1º carro")
	check(board.accept_job(&"job_bridge_delivery", 0), "Bico Tier 0 aceito com bicicleta")
	var money_before: int = needs.money
	var reward: int = board.try_complete_at_position(Vector3(-58.0, 8.2, 82.0), needs)
	check(reward == 35 and needs.money == money_before + 35, "Conclusão de bico Tier 0 paga +$ 35")

	var ramen_before: int = inv.get_count(&"ramen_pack")
	check(shop.buy_item(&"ramen_pack", inv, needs), "Compra na mercearia bem-sucedida")
	check(inv.get_count(&"ramen_pack") == ramen_before + 1, "Item comprado entra na mochila")
	check(not needs.try_spend_money(VillageManager.OLD_CAR_PRICE), "1º Carro Velho bloqueado até atingir $ 450")


func _check_water_bed_depth() -> void:
	var lake_bed: float = _world.height_at(ValleyLayout.LAKE_CENTER.x, ValleyLayout.LAKE_CENTER.y)
	check(
		lake_bed <= ValleyLayout.WATER_Y - 0.6,
		"Fundo do lago abaixo de WATER_Y - 0.6 m (obtido %.2f m)" % lake_bed
	)
	var river_bed: float = _world.height_at(_world.layout.river_center_x(ValleyLayout.BRIDGE_Z), ValleyLayout.BRIDGE_Z)
	check(
		river_bed <= ValleyLayout.WATER_Y - 0.6,
		"Leito do rio sob a ponte abaixo de WATER_Y - 0.6 m (obtido %.2f m)" % river_bed
	)


func _capture_inspection_shots() -> void:
	if is_headless or shots_dir.is_empty():
		return

	await _shoot(
		"map_01_overview",
		Vector3(-260.0, 155.0, 310.0),
		Vector3(20.0, 8.0, -70.0)
	)
	await _shoot(
		"map_02_road_curve",
		Vector3(195.0, _world.height_at(195.0, 10.0) + 12.0, 10.0),
		Vector3(240.0, _world.height_at(240.0, -55.0) + 1.0, -55.0)
	)
	await _shoot(
		"map_03_bridge_side",
		Vector3(-34.0, 16.5, 84.0),
		Vector3(14.0, 6.5, 40.0)
	)
	await _shoot(
		"map_04_bridge_deck",
		Vector3(-42.0, ValleyLayout.BRIDGE_DECK_Y + 2.4, ValleyLayout.BRIDGE_Z),
		Vector3(35.0, ValleyLayout.BRIDGE_DECK_Y + 1.0, ValleyLayout.BRIDGE_Z)
	)
	await _shoot(
		"map_05_river_bank",
		Vector3(96.0, _world.height_at(96.0, 232.0) + 6.5, 232.0),
		Vector3(52.0, ValleyLayout.WATER_Y, 215.0)
	)
	await _shoot(
		"map_06_village_plateau",
		Vector3(-125.0, 34.0, 155.0),
		Vector3(ValleyLayout.VILLAGE_CENTER.x, ValleyLayout.VILLAGE_Y + 1.0, ValleyLayout.VILLAGE_CENTER.y)
	)
	var lake_spot: ScenicSpot = _world.scenic_nodes[0]
	var front_dir: Vector3 = -lake_spot.global_transform.basis.z
	await _shoot(
		"map_07_lake_scenic",
		lake_spot.global_position + front_dir * 4.5 + Vector3(1.5, 1.8, 0.0),
		lake_spot.global_position + Vector3(0.0, 1.4, 0.0)
	)

	# Vilarejo aberto de dia e à noite (23:00 com luzes quentes)
	var lighting := WorldLighting.new()
	lighting.paused = true
	main.add_child(lighting)
	lighting.setup(_world.world_environment, _world.sun_light)

	lighting.set_time(1, 12.0)
	await wait_frames(2)
	await _shoot(
		"map_08_village_day",
		Vector3(-196.0, ValleyLayout.VILLAGE_Y + 9.5, 72.0),
		Vector3(-226.0, ValleyLayout.VILLAGE_Y + 2.0, 110.0)
	)

	lighting.set_time(1, 23.0)
	await wait_frames(3)
	await _shoot(
		"map_09_village_night",
		Vector3(-196.0, ValleyLayout.VILLAGE_Y + 9.5, 72.0),
		Vector3(-226.0, ValleyLayout.VILLAGE_Y + 2.0, 110.0)
	)


func _shoot(shot_name: String, cam_pos: Vector3, target: Vector3) -> void:
	_cam.position = cam_pos
	_cam.look_at(target, Vector3.UP)
	_cam.reset_physics_interpolation()
	await take_shot(shot_name)


func _raycast_down(
	space: PhysicsDirectSpaceState3D, x: float, z: float, mask: int
) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 120.0, z), Vector3(x, -40.0, z), mask)
	return space.intersect_ray(q)
