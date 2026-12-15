extends TestRunner
## Valida invariantes geométricos, físicos e visuais da Fase 1 ("Camping Recanto do Pinhal", --map-test).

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
	_cam.far = 650.0
	_cam.fov = 60.0
	main.add_child(_cam)
	_cam.current = true

	await wait_physics_frames(3)
	await wait_frames(2)

	_check_surface_mask_and_vegetation()
	_check_roads_alignment_and_grade()
	_check_bridge_solid_and_deck()
	_check_perimeter_fence_and_lots()
	_check_camping_services_and_economy()
	await _check_forage_manager_and_surface_rules()
	_check_water_bed_depth()

	await _capture_inspection_shots()
	finish()


func _check_surface_mask_and_vegetation() -> void:
	var mask: SurfaceMask = _world.get_surface_mask()
	check(mask != null, "SurfaceMask gerada em RAM")
	if mask == null:
		return
	check(mask.cell_size <= 0.55, "SurfaceMask alta nitidez <= 0.55 m/célula (obtido %.2f m)" % mask.cell_size)

	var scatter: PropScatter = _world.prop_scatter
	var mms: Array[MultiMeshInstance3D] = scatter.get_all_multimeshes()
	check(mms.size() == 9, "9 camadas de MultiMeshInstance3D geradas (obtido %d)" % mms.size())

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
			if _world.layout.is_under_bridge_span(pos.x, pos.z, -1.5, 3.0):
				under_bridge_hits += 1

	check(total_instances >= 3500, "Floresta densa e sub-bosque populados no camping (obtido %d)" % total_instances)
	check(scatter.tree_transforms.size() >= 650, "Bosques densos com >= 650 árvores (obtido %d)" % scatter.tree_transforms.size())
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
	_validate_road_polyline(space, "Alameda Cascalho", _world.layout.main_road_points, true)
	for i: int in _world.layout.dirt_roads.size():
		_validate_road_polyline(space, "Trilha Terra %d" % (i + 1), _world.layout.dirt_roads[i], false)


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
		if _world.layout.is_under_bridge_span(p.x, p.y, -0.8, 1.5):
			has_prev = false
			continue
		var expected_y: float = _world.height_at(p.x, p.y)
		var hit: Dictionary = _raycast_down(space, p.x, p.y, PhysicsLayers.TERRAIN)
		if hit.is_empty():
			miss_count += 1
			has_prev = false
			continue
		var hit_pos: Vector3 = hit["position"]
		# Ignora quando o raycast acerta a borda do tabuleiro da ponte na cabeceira
		var col_obj: Variant = hit.get("collider", null)
		var col_name: String = String(col_obj.name) if col_obj is Node else str(col_obj)
		var dy: float = absf(hit_pos.y - expected_y)
		if dy > max_delta:
			max_delta = dy
			worst_delta_pos = p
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

	var steps: int = 12
	for i: int in (steps + 1):
		var t: float = float(i) / float(steps)
		var x: float = lerpf(ValleyLayout.BRIDGE_WEST_X, ValleyLayout.BRIDGE_EAST_X, t)
		var hit: Dictionary = _raycast_down(space, x, bz, PhysicsLayers.TERRAIN)
		if hit.is_empty():
			deck_misses += 1
		else:
			var hpos: Vector3 = hit["position"]
			max_deck_err = maxf(max_deck_err, absf(hpos.y - deck_y))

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

	for ab_x: float in [ValleyLayout.BRIDGE_WEST_X - 1.2, ValleyLayout.BRIDGE_EAST_X + 1.2]:
		var hit_ab: Dictionary = _raycast_down(space, ab_x, bz, PhysicsLayers.TERRAIN)
		check(not hit_ab.is_empty(), "Cabeceira da ponte em x=%.1f possui chão sólido" % ab_x)
		if not hit_ab.is_empty():
			var hp: Vector3 = hit_ab["position"]
			check_near(hp.y, deck_y, 0.05, "Cabeceira da ponte em x=%.1f alinhada ao tabuleiro" % ab_x)

	# Regressão anti-z-fighting: terreno sob o tabuleiro deve estar rebaixado (nunca coplanar com o deck)
	var max_under_deck_y: float = -100.0
	for sx: float in [ValleyLayout.BRIDGE_WEST_X + 0.25, ValleyLayout.BRIDGE_WEST_X + 1.0, ValleyLayout.BRIDGE_EAST_X - 1.0, ValleyLayout.BRIDGE_EAST_X - 0.25]:
		for sz_off: float in [-2.0, 0.0, 2.0]:
			max_under_deck_y = maxf(max_under_deck_y, _world.height_at(sx, bz + sz_off))
	check(
		max_under_deck_y <= deck_y - 0.10,
		"Ponte: terreno sob bordas do tabuleiro rebaixado sem z-fighting (max=%.3f vs deck=%.3f)" % [
			max_under_deck_y, deck_y
		]
	)


func _check_perimeter_fence_and_lots() -> void:
	var space: PhysicsDirectSpaceState3D = _world.get_world_3d().direct_space_state
	# Verifica colisão da cerca nas 4 direções saindo de dentro para fora
	var fence_probes: Array[Array] = [
		[Vector3(0.0, 8.0, ValleyLayout.FENCE_MIN_Z + 4.0), Vector3(0.0, 8.0, ValleyLayout.FENCE_MIN_Z - 4.0), "Norte"],
		[Vector3(20.0, 8.0, ValleyLayout.FENCE_MAX_Z - 4.0), Vector3(20.0, 8.0, ValleyLayout.FENCE_MAX_Z + 4.0), "Sul"],
		[Vector3(ValleyLayout.FENCE_MIN_X + 4.0, 8.0, 0.0), Vector3(ValleyLayout.FENCE_MIN_X - 4.0, 8.0, 0.0), "Oeste"],
		[Vector3(ValleyLayout.FENCE_MAX_X - 4.0, 8.0, 0.0), Vector3(ValleyLayout.FENCE_MAX_X + 4.0, 8.0, 0.0), "Leste"],
	]
	for probe: Array in fence_probes:
		var q := PhysicsRayQueryParameters3D.create(probe[0] as Vector3, probe[1] as Vector3, PhysicsLayers.WORLD_SOLID)
		var hit: Dictionary = space.intersect_ray(q)
		check(not hit.is_empty(), "Cerca perimetral %s bloqueia fisicamente (WORLD_SOLID)" % String(probe[2]))

	# Pátio da Portaria/Recepção nivelado
	var vc: Vector2 = ValleyLayout.VILLAGE_CENTER
	var max_v_err: float = 0.0
	for dx: float in [-10.0, 0.0, 10.0]:
		for dz: float in [-7.0, 0.0, 7.0]:
			var hy: float = _world.height_at(vc.x + dx, vc.y + dz)
			max_v_err = maxf(max_v_err, absf(hy - ValleyLayout.VILLAGE_Y))
	check(max_v_err <= 0.10, "Pátio da Recepção nivelado em %.1f m (erro max=%.4f m)" % [ValleyLayout.VILLAGE_Y, max_v_err])

	check(_world.layout.camp_lots.size() == 7, "7 lotes preparados definidos no camping")
	check(_world.scenic_nodes.size() == 5, "5 pontos cênicos instanciados (obtido %d)" % _world.scenic_nodes.size())
	for spot: ScenicSpot in _world.scenic_nodes:
		check(not spot.spot_id.is_empty(), "Ponto cênico possui spot_id")
		check(not spot.tags.is_empty(), "Ponto cênico %s possui tags" % String(spot.spot_id))
		var ground_y: float = _world.height_at(spot.position.x, spot.position.z)
		check_near(spot.position.y, ground_y, 0.05, "Ponto cênico %s apoiado no chão" % String(spot.spot_id))


func _check_camping_services_and_economy() -> void:
	check(_world.village != null, "Estruturas do camping instanciadas")
	if _world.village == null:
		return
	for sid: StringName in [&"shop", &"job_board", &"wifi_plaza", &"bathhouse", &"exit_gate"]:
		check(_world.village.stations.has(sid), "Estação do camping presente: %s" % String(sid))
	check(not _world.village.stations.has(&"car_dealer"), "Oficina removida da Fase 1 (reservada ao futuro Hub)")
	check(not _world.village.stations.has(&"fuel_pump"), "Posto removido da Fase 1 (reservado ao futuro Hub)")

	# Cobertura de sinal: forte na Recepção e no Mirante; sem rede na Mata Funda
	check(
		SignalCoverage.has_signal_at(Vector3(ValleyLayout.VILLAGE_CENTER.x, 6.4, ValleyLayout.VILLAGE_CENTER.y)),
		"Sinal Wi-Fi forte na Recepção do camping"
	)
	check(
		SignalCoverage.has_signal_at(Vector3(ValleyLayout.OVERLOOK_POS.x, ValleyLayout.OVERLOOK_Y, ValleyLayout.OVERLOOK_POS.y)),
		"Sinal disponível no Mirante da Serra"
	)
	check(not SignalCoverage.has_signal_at(Vector3(66.0, 7.6, -14.0)), "Sem rede na Clareira da Mata Funda")

	# Fluxo econômico dos bicos e cantina do camping
	var needs := NeedsSimulator.new()
	var inv := Inventory.new()
	inv.setup_starter_pack()
	var board := JobBoard.new()
	var shop := ShopSystem.new()

	check(not board.accept_job(&"job_overlook_cargo", 0), "Bico Tier 1 bloqueado sem carro")
	check(board.accept_job(&"job_bridge_lanterns", 0), "Bico físico Tier 0 (Lanternas da Ponte) aceito")
	check(board.try_complete_at_position(Vector3(22.0, 6.0, 6.0), needs) == 0, "Bico físico não conclui só por proximidade")
	var money_before: int = needs.money
	for s_idx: int in 3:
		board.advance_progress(needs, s_idx)
	check(board.active_job == null and needs.money == money_before + 40, "Conclusão física 3/3 do bico paga +$ 40")

	var ramen_before: int = inv.get_count(&"ramen_pack")
	check(shop.buy_item(&"ramen_pack", inv, needs), "Compra na Cantina do camping bem-sucedida")
	check(inv.get_count(&"ramen_pack") == ramen_before + 1, "Item comprado entra na mochila")

	# Venda de coleta na Cantina (cogumelos, ervas, amoras e lenha)
	inv.add_item(&"forest_mushroom", 2)
	inv.add_item(&"wild_berry", 1)
	var m_sell: int = needs.money
	check(shop.sell_item(&"forest_mushroom", inv, needs, 2), "Venda de 2 cogumelos na Cantina bem-sucedida")
	check(shop.sell_item(&"wild_berry", inv, needs, 1), "Venda de 1 amora silvestre na Cantina bem-sucedida")
	check(needs.money == m_sell + 20 + 7, "Venda de coleta credita valores exatos ($ 27)")
	check(not shop.sell_item(&"forest_mushroom", inv, needs, 1), "Venda bloqueada quando não há itens suficientes")


func _check_forage_manager_and_surface_rules() -> void:
	var weather := WeatherSystem.new()
	weather.auto_cycle = false
	main.add_child(weather)

	var fm := ForageManager.new()
	fm.name = "MapTestForageManager"
	main.add_child(fm)
	fm.setup(_world, null, weather, null, 1)

	var day1_nodes: Array[ForageNode] = fm.get_active_nodes()
	var day1_mush: int = fm.get_active_nodes_of_item(&"forest_mushroom").size()
	var day1_herb: int = fm.get_active_nodes_of_item(&"wild_herb").size()
	var day1_berry: int = fm.get_active_nodes_of_item(&"wild_berry").size()
	var day1_wood: int = fm.get_active_nodes_of_item(&"firewood").size()

	check(day1_mush == ForageManager.MUSHROOM_BASE_COUNT, "Dia seco spawna %d cogumelos (obtido %d)" % [ForageManager.MUSHROOM_BASE_COUNT, day1_mush])
	check(day1_herb == ForageManager.HERB_COUNT, "Ervas para chá spawnam (%d)" % day1_herb)
	check(day1_berry == ForageManager.BERRY_COUNT, "Amoras silvestres spawnam (%d)" % day1_berry)
	check(day1_wood == ForageManager.FIREWOOD_COUNT, "Lenha/galhos secos spawnam (%d)" % day1_wood)

	var mask: SurfaceMask = _world.get_surface_mask()
	var invalid_surface_hits: int = 0
	var lot_or_bridge_hits: int = 0
	for fn: ForageNode in day1_nodes:
		var surf: int = mask.get_surface_at(fn.position.x, fn.position.z)
		if mask.is_prohibited_for_vegetation(surf):
			invalid_surface_hits += 1
		if _world.layout.is_under_bridge_span(fn.position.x, fn.position.z, -2.0, 4.0) or _world.layout.is_inside_camp_lot(fn.position.x, fn.position.z, 0.2):
			lot_or_bridge_hits += 1
	check(invalid_surface_hits == 0, "Zero itens de coleta em água/estrada/portaria (violações=%d)" % invalid_surface_hits)
	check(lot_or_bridge_hits == 0, "Zero itens de coleta sob ponte ou dentro de lotes (violações=%d)" % lot_or_bridge_hits)

	# Encontra dia seguinte a chuva na previsão determinística para validar dobro de cogumelos (2x)
	var rain_follow_day: int = -1
	for d: int in range(2, 20):
		if weather.forecast.had_rain_previous_day(d):
			rain_follow_day = d
			break
	check(rain_follow_day > 1, "Previsão determinística inclui dia após chuva (%d)" % rain_follow_day)
	if rain_follow_day > 1:
		fm.refresh_for_day(rain_follow_day, false)
		var post_rain_mush: int = fm.get_active_nodes_of_item(&"forest_mushroom").size()
		check(post_rain_mush == ForageManager.MUSHROOM_RAIN_COUNT, "Após dia de chuva cogumelos dobram para %d (obtido %d)" % [ForageManager.MUSHROOM_RAIN_COUNT, post_rain_mush])

	fm.refresh_for_day(1, true)
	check(fm.get_active_nodes_of_item(&"forest_mushroom").size() == ForageManager.MUSHROOM_RAIN_COUNT, "Durante chuva cogumelos também dobram para 10")

	fm.queue_free()
	weather.queue_free()
	await wait_frames(2)


func _check_water_bed_depth() -> void:
	var lake_bed: float = _world.height_at(ValleyLayout.LAKE_CENTER.x, ValleyLayout.LAKE_CENTER.y)
	check(
		lake_bed <= ValleyLayout.WATER_Y - 0.6,
		"Fundo do Poço da Nascente abaixo de WATER_Y - 0.6 m (obtido %.2f m)" % lake_bed
	)
	var river_bed: float = _world.height_at(_world.layout.river_center_x(ValleyLayout.BRIDGE_Z), ValleyLayout.BRIDGE_Z)
	check(
		river_bed <= ValleyLayout.WATER_Y - 0.6,
		"Leito do riacho sob a ponte abaixo de WATER_Y - 0.6 m (obtido %.2f m)" % river_bed
	)


func _capture_inspection_shots() -> void:
	if is_headless or shots_dir.is_empty():
		return

	# 1) Panorâmica aérea do camping cercado abraçado pelas colinas arborizadas
	await _shoot("map_01_overview", Vector3(-68.0, 68.0, 108.0), Vector3(8.0, 6.0, -8.0))
	# 2) Close da estrada de cascalho + trilha de terra + toras laterais (validar nitidez zero blur!)
	await _shoot("map_02_road_curve", Vector3(-16.0, _world.height_at(-16.0, 44.0) + 3.2, 44.0), Vector3(-6.0, _world.height_at(-6.0, 26.0) + 0.4, 26.0))
	# 3) Vista lateral da ponte sobre o Riacho das Pedras com floresta e samambaias
	await _shoot("map_03_bridge_side", Vector3(4.0, 10.5, 22.0), Vector3(23.0, 5.2, 6.0))
	# 4) Vista em 1ª pessoa chegando na ponte (comparação direta com versão anterior!)
	await _shoot("map_04_bridge_deck", Vector3(3.0, ValleyLayout.BRIDGE_DECK_Y + 2.0, ValleyLayout.BRIDGE_Z), Vector3(34.0, ValleyLayout.BRIDGE_DECK_Y + 0.8, ValleyLayout.BRIDGE_Z))
	# 5) Close de um lote sombreado com deck de madeira e mesa no Bosque dos Pinheiros
	await _shoot("map_05_camp_lot_deck", Vector3(-37.0, _world.height_at(-37.0, 32.0) + 3.2, 32.0), Vector3(-46.0, _world.height_at(-46.0, 26.0) + 0.6, 26.0))
	# 6) Vista do deck do Mirante da Serra olhando o camping inteiro lá embaixo
	await _shoot("map_06_overlook_vista", Vector3(58.5, ValleyLayout.OVERLOOK_Y + 2.4, -50.8), Vector3(-6.0, 6.0, 14.0))

	# 7-9) Dia e Noite na Recepção/Portaria e Área de Convivência (fogueira + varal de luzinhas!)
	var lighting := WorldLighting.new()
	lighting.paused = true
	main.add_child(lighting)
	lighting.setup(_world.world_environment, _world.sun_light)

	lighting.set_time(1, 12.0)
	await wait_frames(2)
	await _shoot("map_07_reception_day", Vector3(-6.0, ValleyLayout.VILLAGE_Y + 4.8, 70.0), Vector3(-22.0, ValleyLayout.VILLAGE_Y + 1.8, 54.0))

	lighting.set_time(1, 22.5)
	await wait_frames(3)
	await _shoot("map_08_reception_night", Vector3(-6.0, ValleyLayout.VILLAGE_Y + 4.8, 70.0), Vector3(-22.0, ValleyLayout.VILLAGE_Y + 1.8, 54.0))
	await _shoot("map_09_convivencia_night", Vector3(-9.0, ValleyLayout.CONVIVENCIA_Y + 4.2, 32.0), Vector3(-24.0, ValleyLayout.CONVIVENCIA_Y + 1.6, 21.0))

	# 10) Foto de coleta real na mata (cogumelos / ervas / amoras) durante o dia
	lighting.set_time(1, 10.5)
	var shot_fm := ForageManager.new()
	main.add_child(shot_fm)
	shot_fm.setup(_world, null, null, null, 1)
	shot_fm.refresh_for_day(1, true)
	var mush_list: Array[ForageNode] = shot_fm.get_active_nodes_of_item(&"forest_mushroom")
	if not mush_list.is_empty():
		var mp: Vector3 = mush_list[0].global_position
		await _shoot("map_10_forage_woods", mp + Vector3(1.8, 1.3, 2.2), mp + Vector3(0.0, 0.25, 0.0))
	shot_fm.queue_free()

	# 11) Foto das 3 lanternas acesas na Ponte do Riacho à noite
	lighting.set_time(1, 22.5)
	var shot_vm := VillageManager.new()
	main.add_child(shot_vm)
	shot_vm.setup(_world, null, null)
	shot_vm.job_board.completed_ids.append(&"job_bridge_lanterns")
	var shot_jp := JobPropsController.new()
	main.add_child(shot_jp)
	shot_jp.setup(_world, null, null, shot_vm, lighting, null)
	await wait_frames(3)
	await _shoot("map_11_bridge_lanterns_night", Vector3(10.0, ValleyLayout.BRIDGE_DECK_Y + 2.8, ValleyLayout.BRIDGE_Z + 5.5), Vector3(23.0, ValleyLayout.BRIDGE_DECK_Y + 1.1, ValleyLayout.BRIDGE_Z))
	shot_jp.queue_free()
	shot_vm.queue_free()
	await wait_frames(2)


func _shoot(shot_name: String, cam_pos: Vector3, target: Vector3) -> void:
	_cam.position = cam_pos
	_cam.look_at(target, Vector3.UP)
	_cam.reset_physics_interpolation()
	await take_shot(shot_name)


func _raycast_down(
	space: PhysicsDirectSpaceState3D, x: float, z: float, mask: int
) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 80.0, z), Vector3(x, -20.0, z), mask)
	return space.intersect_ray(q)
