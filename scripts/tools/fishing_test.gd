extends TestRunner
## Valida Issue #15 (Pesca Relaxante): sorteio determinístico (100x), puxada cozy,
## Poço da Nascente e Prainha do Riacho, Cantina, Peixe Grelhado, Diário, VibeTube, Pesque & Solte e Save (--fishing-test).


func run() -> void:
	_test_species_weights_100_rolls_fixed_seed()
	_test_reel_simulation_cozy()
	_test_cooking_polymorphic_and_shop()
	_test_spatial_cast_validation_pure()
	await _test_game_session_fishing_flow_and_shots()
	finish()


func _test_species_weights_100_rolls_fixed_seed() -> void:
	var fs_a := FishingSystem.new(202615)
	var fs_b := FishingSystem.new(202615)

	var day_clear_counts: Dictionary[StringName, int] = {}
	var day_rain_counts: Dictionary[StringName, int] = {}
	var golden_counts: Dictionary[StringName, int] = {}
	var night_counts: Dictionary[StringName, int] = {}
	var deterministic_ok: bool = true
	var valid_sizes_ok: bool = true

	for i: int in 100:
		var r_a: Dictionary = fs_a.roll_catch(FishingSystem.SPOT_SPRING_POND, 12.0, &"clear")
		var r_b: Dictionary = fs_b.roll_catch(FishingSystem.SPOT_SPRING_POND, 12.0, &"clear")
		if r_a["fish_id"] != r_b["fish_id"] or not is_equal_approx(float(r_a["size_cm"]), float(r_b["size_cm"])):
			deterministic_ok = false
		_accum_roll(day_clear_counts, r_a)
		if not _check_roll_valid(r_a):
			valid_sizes_ok = false

	var rng_rain := make_rng(9191)
	var rng_gold := make_rng(9292)
	var rng_night := make_rng(9393)
	for i: int in 100:
		var rr: Dictionary = fs_a.roll_catch(FishingSystem.SPOT_SPRING_POND, 14.0, &"rain", rng_rain)
		var rg: Dictionary = fs_a.roll_catch(FishingSystem.SPOT_SPRING_POND, 18.0, &"clear", rng_gold)
		var rn: Dictionary = fs_a.roll_catch(FishingSystem.SPOT_CREEK_BEACH, 22.5, &"clear", rng_night)
		_accum_roll(day_rain_counts, rr)
		_accum_roll(golden_counts, rg)
		_accum_roll(night_counts, rn)
		if not _check_roll_valid(rr) or not _check_roll_valid(rg) or not _check_roll_valid(rn):
			valid_sizes_ok = false

	check(deterministic_ok, "100 sorteios com seed fixa são 100%% determinísticos")
	check(valid_sizes_ok, "Todos os 400 sorteios têm tamanho em cm válido e zero NaN")
	check(
		int(day_clear_counts.get(FishingSystem.FISH_CATFISH, 0)) == 0
		and int(day_rain_counts.get(FishingSystem.FISH_CATFISH, 0)) == 0,
		"Bagre Noturno nunca aparece durante o dia (obtido clear=%d, rain=%d)" % [
			int(day_clear_counts.get(FishingSystem.FISH_CATFISH, 0)),
			int(day_rain_counts.get(FishingSystem.FISH_CATFISH, 0)),
		]
	)
	check(
		int(night_counts.get(FishingSystem.FISH_CATFISH, 0)) >= 25,
		"Bagre Noturno aparece com frequência à noite (%d/100)" % int(night_counts.get(FishingSystem.FISH_CATFISH, 0))
	)

	var carp_clear: int = int(day_clear_counts.get(FishingSystem.FISH_GOLDEN_CARP, 0))
	var carp_rain: int = int(day_rain_counts.get(FishingSystem.FISH_GOLDEN_CARP, 0))
	var carp_gold: int = int(golden_counts.get(FishingSystem.FISH_GOLDEN_CARP, 0))
	check(
		carp_rain >= carp_clear * 3 and carp_gold >= carp_clear * 2 + 2,
		"Carpa Dourada recebe boost forte na chuva (%d/100) e golden hour (%d/100) vs dia claro (%d/100)" % [
			carp_rain, carp_gold, carp_clear
		]
	)
	check(
		int(golden_counts.get(FishingSystem.FISH_TROUT, 0)) >= 12,
		"Truta da Nascente frequente no Poço da Nascente na golden hour (%d/100)" % int(golden_counts.get(FishingSystem.FISH_TROUT, 0))
	)


func _test_reel_simulation_cozy() -> void:
	var fs := FishingSystem.new(4444)
	var carp_spec: Dictionary = fs.roll_catch(FishingSystem.SPOT_SPRING_POND, 18.0, &"rain")
	carp_spec["tension_mult"] = 1.24
	fs.start_reel(carp_spec)

	var elapsed: float = 0.0
	var snap: Dictionary = fs.get_reel_snapshot()
	while (snap["state"] as StringName) == &"reeling" and elapsed < 10.0:
		var pull: bool = fs.reel_tension < 0.74
		snap = fs.step_reel(0.05, pull)
		elapsed += 0.05
		check(not is_nan(float(snap["tension"])) and not is_nan(float(snap["progress"])), "step_reel sem NaN")

	check((snap["state"] as StringName) == &"caught", "Puxada equilibrada captura com sucesso em %.2f s" % elapsed)
	check(elapsed >= 2.2 and elapsed <= 6.0, "Duração da puxada fica na faixa cozy (%.2f s)" % elapsed)

	# Soltar totalmente por > 5 s faz o peixe soltar tranquilamente (nunca quebra a vara!)
	fs.start_reel(carp_spec)
	var t_esc: float = 0.0
	var esc_snap: Dictionary = fs.get_reel_snapshot()
	while (esc_snap["state"] as StringName) == &"reeling" and t_esc < 8.0:
		esc_snap = fs.step_reel(0.1, false)
		t_esc += 0.1
	check((esc_snap["state"] as StringName) == &"escaped", "Soltar a linha por muito tempo faz peixe escapar sem quebrar vara")


func _test_cooking_polymorphic_and_shop() -> void:
	var shop := ShopSystem.new()
	var rod: ItemData = shop.get_item(FishingSystem.ROD_ITEM_ID)
	check(rod != null and rod.price == 90, "Cantina vende vara de pesca (fishing_rod) por $ 90")

	var inv := Inventory.new()
	var needs := NeedsSimulator.new()
	needs.money = 200
	check(shop.buy_item(FishingSystem.ROD_ITEM_ID, inv, needs), "Compra vara de pesca na Cantina")
	check(not shop.buy_item(FishingSystem.ROD_ITEM_ID, inv, needs), "Bloqueia comprar 2ª vara de pesca duplicada")
	check(needs.money == 110, "Debita exatamente $ 90 pela vara")

	# Venda de todas as 5 espécies
	for fid: StringName in FishingSystem.FISH_GROUP_IDS:
		inv.add_item(fid, 1)
		var m_before: int = needs.money
		var expected_p: int = int(FishingSystem.get_species_spec(fid)["price"])
		check(shop.sell_item(fid, inv, needs, 1), "Cantina aceita vender %s" % String(fid))
		check(needs.money == m_before + expected_p, "Venda de %s paga $ %d" % [String(fid), expected_p])

	# Receita polimórfica consome o peixe de menor valor primeiro
	var cooking := CookingSystem.new()
	var grilled: RecipeData = cooking.get_recipe(&"grilled_fish")
	check(grilled != null, "CookingSystem registra receita Peixe Grelhado na Brasa (grilled_fish)")
	inv.add_item(FishingSystem.FISH_GOLDEN_CARP, 1)
	inv.add_item(FishingSystem.FISH_LAMBARI, 1)
	needs.hunger = 25.0
	needs.comfort = 40.0
	needs.energy = 50.0
	check(cooking.can_cook(grilled, inv), "can_cook reconhece peixes via ingredient_group")
	check(cooking.cook(grilled, inv, needs, true), "Prepara Peixe Grelhado na Brasa Caprichado ★")
	check(
		inv.get_count(FishingSystem.FISH_LAMBARI) == 0 and inv.get_count(FishingSystem.FISH_GOLDEN_CARP) == 1,
		"Peixe Grelhado consome o peixe de menor valor (Lambari $14) preservando Carpa Dourada ($65)"
	)
	check_near(needs.hunger, 83.0, 0.1, "Peixe Grelhado restaura +58 de fome")
	check_near(needs.comfort, 80.5, 0.1, "Peixe Grelhado Caprichado restaura +40.5 de conforto (30 * 1.35)")
	check_near(needs.energy, 60.0, 0.1, "Peixe Grelhado restaura +10 de energia")
	check(needs.buffs.has_buff(CookingBuffs.BUFF_WELL_FED), "Peixe Grelhado Caprichado aplica buff Bem Alimentado")


func _test_spatial_cast_validation_pure() -> void:
	var layout := ValleyLayout.new()
	var terrain := TerrainGenerator.new()
	terrain.generate(layout)
	var mask: SurfaceMask = terrain.surface_mask

	# 1) Margem Oeste do Poço da Nascente de costas para o lago -> encontra ponto válido + gira yaw para água
	var pond_shore := Vector3(5.2, terrain.height_at(5.2, -54.0), -54.0)
	var res_pond: Dictionary = FishingSystem.find_fishing_cast_point(layout, mask, pond_shore, Vector3(-1.0, 0.0, 0.0))
	check(bool(res_pond.get("valid", false)), "Margem do Poço da Nascente permite pesca mesmo olhando de costas")
	if bool(res_pond.get("valid", false)):
		var bp: Vector3 = res_pond["bobber_pos"] as Vector3
		check((res_pond["spot_id"] as StringName) == FishingSystem.SPOT_SPRING_POND, "Detecta zona Poço da Nascente")
		check(layout.water_distance(bp.x, bp.z) < -1.0, "Boia no Poço fica em water_distance < -1.0 (%.2f)" % layout.water_distance(bp.x, bp.z))
		check(not layout.is_under_bridge_span(bp.x, bp.z), "Boia fora do vão da ponte")

	# 2) Margem Leste da Prainha do Riacho
	var rcx: float = layout.river_center_x(47.0)
	var beach_x: float = rcx + 7.2
	var beach_shore := Vector3(beach_x, terrain.height_at(beach_x, 47.0), 47.0)
	var res_beach: Dictionary = FishingSystem.find_fishing_cast_point(layout, mask, beach_shore, Vector3(-1.0, 0.0, 0.0))
	check(bool(res_beach.get("valid", false)), "Margem da Prainha do Riacho permite pesca")
	if bool(res_beach.get("valid", false)):
		var bpb: Vector3 = res_beach["bobber_pos"] as Vector3
		check((res_beach["spot_id"] as StringName) == FishingSystem.SPOT_CREEK_BEACH, "Detecta zona Prainha do Riacho")
		check(layout.water_distance(bpb.x, bpb.z) < -1.0, "Boia na Prainha fica em water_distance < -1.0")

	# 3) Sobre a ponte ou na Recepção -> rejeitado
	var on_bridge := Vector3(22.0, ValleyLayout.BRIDGE_DECK_Y + 0.1, ValleyLayout.BRIDGE_Z)
	check(not bool(FishingSystem.find_fishing_cast_point(layout, mask, on_bridge, Vector3.FORWARD).get("valid", false)), "Rejeita pesca no vão da ponte")
	var at_village := Vector3(ValleyLayout.VILLAGE_CENTER.x, ValleyLayout.VILLAGE_Y, ValleyLayout.VILLAGE_CENTER.y)
	check(not bool(FishingSystem.find_fishing_cast_point(layout, mask, at_village, Vector3.FORWARD).get("valid", false)), "Rejeita pesca longe da água (Cantina)")


func _test_game_session_fishing_flow_and_shots() -> void:
	await wait_frames(1)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var session := GameSession.new()
	session.name = "FishingTestSession"
	main.add_child(session)
	session.build_session(false)
	session.lighting.paused = true
	session.weather.auto_cycle = false
	session.lighting.set_time(2, 17.5)
	session.weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	await wait_physics_frames(3)
	session.player.activate_camera()

	var fc: FishingController = session.fishing_controller
	var fhud: FishingHUD = session.fishing_hud
	var player: PlayerController = session.player
	check(fc != null and fhud != null, "GameSession instancia FishingController e FishingHUD")

	# Posição firme na margem Oeste do Poço da Nascente
	var pond_px: float = 5.4
	var pond_pz: float = -54.0
	var pond_pos := Vector3(pond_px, session.world.height_at(pond_px, pond_pz) + 0.08, pond_pz)
	player.teleport_to(pond_pos, deg_to_rad(90.0)) # de costas (-X) inicialmente!
	await wait_physics_frames(2)

	check(not fc.can_interact(player), "Sem vara na mochila, prompt de pesca não ativa")
	player.needs.money = 140
	check(session.village_manager.buy_shop_item(FishingSystem.ROD_ITEM_ID), "Compra vara de pesca pela VillageManager ($ 90)")
	check(fc.can_interact(player), "Com vara na mochila na margem do Poço, FishingController habilita interação")

	player.interaction.update_target(player, player.camera_pivot.global_position, -player.camera.global_transform.basis.z)
	check(player.interaction.current_target == fc, "InteractionComponent seleciona FishingController na margem")
	check(player.interaction.current_prompt.contains("Pescar aqui"), "Prompt exibe '[E] Pescar aqui'")

	# Inicia pesca (estava de costas -> gira automaticamente para o lago)
	player.set_view_mode(true, true)
	fc.interact(player)
	check(player.current_state == PlayerController.PlayerState.FISHING, "Interagir inicia PlayerState.FISHING")

	for _i: int in 14:
		fc.step_fishing(0.05, 0)
		await wait_physics_frames(1)

	check(fc.phase == FishingController.Phase.WAITING, "Após arremesso, boia pousa em Phase.WAITING")
	check_near(fc.bobber_node.global_position.y, ValleyLayout.WATER_Y, 0.08, "Boia flutua exatamente em ValleyLayout.WATER_Y")
	check(
		session.world.layout.water_distance(fc.bobber_node.global_position.x, fc.bobber_node.global_position.z) < -1.0,
		"Boia arremessada está dentro do Poço (water_distance < -1.0)"
	)
	check(fc.rod_node.visible and fc.line_mesh_instance.visible, "Vara 3D e linha estão visíveis na pesca")
	var to_bob: Vector3 = fc.bobber_node.global_position - player.global_position
	to_bob.y = 0.0
	var facing_flat: Vector3 = -Basis(Vector3.UP, player.rotation.y).z
	check(
		facing_flat.normalized().dot(to_bob.normalized()) > 0.90 and cos(angle_difference(player.rotation.y, deg_to_rad(90.0))) < 0.2,
		"Avatar girou automaticamente para encarar a boia na água"
	)

	# Save durante PlayerState.FISHING deve serializar como ON_FOOT
	var ser: Dictionary[String, Variant] = session.serialize_session()
	var ser_player: Dictionary = ser["player"] as Dictionary
	check(String(ser_player.get("state", "")) == "ON_FOOT", "Save durante pesca serializa estado seguro 'ON_FOOT'")

	# Foto 1: 3ª pessoa pescando no Poço da Nascente
	check(player.is_third_person, "Pesca mantém câmera em 3ª pessoa quando configurada")
	player.set_camera_orbit_yaw(deg_to_rad(-42.0))
	await wait_frames(4)
	await take_shot("fishing_01_spring_pond_3p")

	# Foto 2: 1ª pessoa pescando no Poço da Nascente (vara visível em 1ª pessoa!)
	player.set_view_mode(false, true)
	player.set_camera_orbit_yaw(0.0)
	player.camera_rig.pitch = deg_to_rad(-16.0)
	player.camera_rig.apply_angles(player.current_state, player.is_third_person, 0.0, 0.0)
	await wait_frames(4)
	await take_shot("fishing_02_spring_pond_1p")

	# Grava Vlog enquanto pesca -> tag fishing_vlog
	var clip_fishing: ClipData = session.clip_capture.capture_clip()
	check(clip_fishing.tags.has(&"fishing_vlog"), "ClipCapture detecta tag fishing_vlog enquanto pesca")

	# Dispara mordida de Carpa Dourada -> puxada -> foto da barra UI -> captura!
	var carp_catch := {
		"fish_id": FishingSystem.FISH_GOLDEN_CARP,
		"display_name": "Carpa Dourada",
		"rarity": &"rare",
		"rarity_label": "Rara",
		"sell_price": 65,
		"size_cm": 58.4,
		"tension_mult": 1.24,
		"is_rare": true,
	}
	fc.force_bite_now(carp_catch)
	check(fc.phase == FishingController.Phase.BITE_REELING, "Mordida entra em Phase.BITE_REELING")
	check(fhud.is_reel_bar_visible(), "FishingHUD exibe barra de tensão/progresso na mordida")

	for _i: int in 22:
		fc.step_fishing(0.05, 1)
		await wait_frames(1)
	await take_shot("fishing_03_reeling_ui")

	var guard: int = 0
	while fc.phase == FishingController.Phase.BITE_REELING and guard < 180:
		guard += 1
		var do_pull: int = 1 if fc.system.reel_tension < 0.74 else 0
		fc.step_fishing(0.05, do_pull)

	check(fc.phase == FishingController.Phase.IDLE_SHORE, "Puxada conclui captura voltando para IDLE_SHORE")
	check(player.inventory.get_count(FishingSystem.FISH_GOLDEN_CARP) == 1, "Carpa Dourada entra na mochila")
	check(session.journal.fish_caught.has(FishingSystem.FISH_GOLDEN_CARP), "Carpa Dourada registrada no NomadJournal")
	check_near(session.journal.get_fish_best_cm(FishingSystem.FISH_GOLDEN_CARP), 58.4, 0.1, "Maior tamanho (58.4 cm) salvo no Diário")
	check(fhud.is_catch_card_visible(), "Cartão de captura exibido no FishingHUD")
	await wait_frames(2)
	await take_shot("fishing_04_catch_card")

	# Gravar clipe nos 20 s após fisgar Carpa Dourada -> fishing_vlog + rare_catch + comentários reativos!
	var clip_rare: ClipData = session.clip_capture.capture_clip()
	check(clip_rare.tags.has(&"fishing_vlog") and clip_rare.tags.has(&"rare_catch"), "Clipe pós-captura detecta fishing_vlog e rare_catch")
	check(clip_rare.has_rare_night_event, "Carpa Dourada ativa bônus de raridade no clipe")

	var cgen := VibeTubeComments.new()
	var vid_fish := VideoData.new()
	vid_fish.video_id = &"vid_fish"
	vid_fish.tags = [&"fishing_vlog", &"rare_catch"]
	vid_fish.target_views = 1800
	var fish_cms: Array[Dictionary] = cgen.generate_comments(vid_fish, make_rng(5151), 0.85, {})
	var has_fish_cm: bool = false
	for cm: Dictionary in fish_cms:
		var t_str: String = String(cm.get("tag", ""))
		if t_str == "fishing_vlog" or t_str == "rare_catch":
			has_fish_cm = true
			break
	check(has_fish_cm, "VibeTubeComments gera comentário reativo a fishing_vlog / rare_catch")

	# Cenário Mochila Cheia (*Pesque & Solte*): +8 Conforto + registra no Diário sem travar!
	while player.inventory.free_units() > 0:
		player.inventory.add_item(&"firewood", 1)
	check(player.inventory.free_units() == 0, "Mochila preenchida até free_units() == 0")

	player.needs.comfort = 45.0
	check(fc.recast_from_shore(), "Re-arremessa a partir da margem")
	for _i: int in 14:
		fc.step_fishing(0.05, 0)
	var trout_catch := {
		"fish_id": FishingSystem.FISH_TROUT,
		"display_name": "Truta da Nascente",
		"rarity": &"uncommon",
		"rarity_label": "Incomum",
		"sell_price": 34,
		"size_cm": 39.2,
		"tension_mult": 1.12,
		"is_rare": true,
	}
	fc.force_bite_now(trout_catch)
	var g2: int = 0
	while fc.phase == FishingController.Phase.BITE_REELING and g2 < 180:
		g2 += 1
		fc.step_fishing(0.05, 1 if fc.system.reel_tension < 0.74 else 0)
	check(player.inventory.get_count(FishingSystem.FISH_TROUT) == 0, "Com mochila cheia, peixe é solto (Pesque & Solte)")
	check(session.journal.fish_caught.has(FishingSystem.FISH_TROUT), "Pesque & Solte ainda registra espécie no NomadJournal")
	check_near(session.journal.get_fish_best_cm(FishingSystem.FISH_TROUT), 39.2, 0.1, "Pesque & Solte registra maior tamanho no Diário")
	check_near(player.needs.comfort, 53.0, 0.2, "Pesque & Solte concede +8 de Conforto")

	# Esc sai imediatamente para ON_FOOT
	var esc_ev := InputEventAction.new()
	esc_ev.action = &"cancel"
	esc_ev.pressed = true
	player._unhandled_input(esc_ev)
	check(player.current_state == PlayerController.PlayerState.ON_FOOT, "[Esc] retorna instantaneamente de FISHING para ON_FOOT")
	check(fc.phase == FishingController.Phase.INACTIVE, "FishingController volta a INACTIVE ao cancelar")
	fhud.hide_catch_card()

	# Prainha do Riacho + fotografia + cozinha + Diário + Save/Load
	player.inventory.remove_item(&"firewood", 2)
	var rcx: float = session.world.layout.river_center_x(47.0)
	var bx: float = rcx + 6.8
	player.teleport_to(Vector3(bx, session.world.height_at(bx, 47.0) + 0.08, 47.0), deg_to_rad(90.0))
	player.set_view_mode(true, true)
	await wait_physics_frames(2)
	check(fc.start_fishing(), "Inicia pesca na margem da Prainha do Riacho")
	for _i: int in 14:
		fc.step_fishing(0.05, 0)
		await wait_physics_frames(1)
	player.set_camera_orbit_yaw(deg_to_rad(32.0))
	await wait_frames(4)
	await take_shot("fishing_05_creek_beach_3p")
	fc.cancel_fishing()

	# Adiciona Lambari -> prepara Peixe Grelhado na Brasa -> consome Lambari e mantém Carpa -> registra receita
	player.inventory.add_item(FishingSystem.FISH_LAMBARI, 1)
	check(session.camp_manager.cook_recipe(&"grilled_fish", true), "Prepara Peixe Grelhado na Brasa via CampManager")
	check(
		player.inventory.get_count(FishingSystem.FISH_LAMBARI) == 0
		and player.inventory.get_count(FishingSystem.FISH_GOLDEN_CARP) == 1,
		"CampManager consome peixe de menor valor na receita"
	)
	check(session.journal.recipes_cooked.has(&"grilled_fish"), "Receita Peixe Grelhado registrada no NomadJournal")

	session.vibetube_ui.open_journal()
	await wait_frames(3)
	var j_scroll: ScrollContainer = session.vibetube_ui._tab_scrolls.get(&"journal", null) as ScrollContainer
	if j_scroll != null:
		j_scroll.scroll_vertical = 9999
	await wait_frames(2)
	await take_shot("fishing_06_journal_fish")
	session.vibetube_ui.close_all()

	# Save / Load preservando vara e peixes no Diário
	var save_path: String = temp_user_path("test_fishing_session", "json")
	check(session.save_session(save_path) == OK, "Save da sessão após pesca retorna OK")
	session.journal.clear()
	player.inventory.remove_item(FishingSystem.ROD_ITEM_ID, 1)
	session.apply_saved_state(SaveSystem.load_game(save_path))
	check(player.inventory.has_item(FishingSystem.ROD_ITEM_ID), "Reload restaura vara de pesca na mochila")
	check(
		session.journal.fish_caught.has(FishingSystem.FISH_GOLDEN_CARP)
		and session.journal.fish_caught.has(FishingSystem.FISH_TROUT),
		"Reload restaura espécies pescadas no NomadJournal"
	)
	check_near(session.journal.get_fish_best_cm(FishingSystem.FISH_GOLDEN_CARP), 58.4, 0.1, "Reload restaura tamanho recorde em cm")

	session.queue_free()
	await wait_frames(4)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(
		orphans_after == orphans_before,
		"GameSession com FishingController encerra com 0 órfãos (antes=%d, depois=%d)" % [orphans_before, orphans_after]
	)


func _accum_roll(counts: Dictionary[StringName, int], roll: Dictionary) -> void:
	var fid: StringName = roll["fish_id"] as StringName
	counts[fid] = int(counts.get(fid, 0)) + 1


func _check_roll_valid(roll: Dictionary) -> bool:
	var fid: StringName = roll.get("fish_id", &"") as StringName
	var cm: float = float(roll.get("size_cm", -1.0))
	var price: int = int(roll.get("sell_price", 0))
	if fid.is_empty() or is_nan(cm) or is_inf(cm) or cm <= 0.0 or price <= 0:
		return false
	var spec: Dictionary = FishingSystem.get_species_spec(fid)
	if spec.is_empty():
		return false
	return cm >= float(spec["min_cm"]) - 0.05 and cm <= float(spec["max_cm"]) + 0.05
