extends TestRunner
## Valida Issue #16 (Vida Social no Camping: Campistas Visitantes Rotativos e Mascote Pipoca) (--social-test).


func run() -> void:
	_test_visitor_schedule_pure()
	_test_waypoints_and_audio_pure()
	await _test_game_session_social_flow_and_shots()
	finish()


func _test_visitor_schedule_pure() -> void:
	var sched_a := VisitorSchedule.new(202616)
	var sched_b := VisitorSchedule.new(202616)

	var det_ok: bool = true
	var count_ok: bool = true
	var bench_ok: bool = true
	var leo_on_guitar_night: bool = false
	var blocked_ok: bool = true

	var blocked: Array[StringName] = [&"lote_01", &"lote_04"]
	for d: int in range(1, 21):
		var list_a: Array[Dictionary] = sched_a.select_visitors_for_day(d, blocked)
		var list_b: Array[Dictionary] = sched_b.select_visitors_for_day(d, blocked)
		if list_a.size() != list_b.size():
			det_ok = false
		if list_a.size() < 2 or list_a.size() > 3:
			count_ok = false
		var seen_lots: Array[StringName] = []
		for i: int in list_a.size():
			var ea: Dictionary = list_a[i]
			var eb: Dictionary = list_b[i]
			if ea["visitor_id"] != eb["visitor_id"] or ea["lot_id"] != eb["lot_id"]:
				det_ok = false
			var lid: StringName = ea["lot_id"] as StringName
			if blocked.has(lid) or seen_lots.has(lid):
				blocked_ok = false
			seen_lots.append(lid)
			if int(ea["bench_slot"]) < 0 or int(ea["bench_slot"]) >= 3:
				bench_ok = false
			if d == 3 and (ea["visitor_id"] as StringName) == &"leo":
				leo_on_guitar_night = true

	check(det_ok, "VisitorSchedule sorteia visitantes e lotes de forma 100%% determinística")
	check(count_ok, "VisitorSchedule seleciona 2 a 3 visitantes por dia em todos os 20 dias")
	check(blocked_ok, "VisitorSchedule NUNCA escolhe lotes bloqueados pelo jogador nem repete lotes")
	check(bench_ok, "Bancos atribuídos aos visitantes ficam estritamente em 0..2 (reservando banco 3)")
	check(leo_on_guitar_night, "Noite do Violão (Dia 3) garante presença de Leo do Violão")

	# Mini-pedido espontâneo: dinheiro + +15..+40 inscritos imediatos + não repete no mesmo dia
	var day1_list: Array[Dictionary] = sched_a.select_visitors_for_day(1, [])
	var req1: Dictionary = sched_a.get_daily_mini_request(1, day1_list)
	check(not req1.is_empty(), "Mini-pedido diário sorteado para visitante ativo do Dia 1")
	var req_vid: StringName = req1["visitor_id"] as StringName
	var req_item: StringName = req1["item_id"] as StringName
	var req_qty: int = int(req1["qty"])
	var inv := Inventory.new()
	inv.add_item(req_item, req_qty)
	var needs := NeedsSimulator.new()
	var vt := VibeTubeSimulator.new(1234)
	var money_before: int = needs.money
	var subs_before: int = vt.subscribers
	var res: Dictionary = sched_a.fulfill_daily_request(1, req_vid, day1_list, inv, needs, vt)
	check(bool(res.get("ok", false)), "Entrega do mini-pedido conclui com sucesso")
	check(needs.money == money_before + int(req1["reward_money"]), "Mini-pedido paga dinheiro combinado")
	var subs_gain: int = vt.subscribers - subs_before
	check(subs_gain >= 15 and subs_gain <= 40, "Shoutout do mini-pedido concede +15..+40 inscritos (obtido +%d)" % subs_gain)
	inv.add_item(req_item, req_qty)
	check(
		not bool(sched_a.fulfill_daily_request(1, req_vid, day1_list, inv, needs, vt).get("ok", false)),
		"Mesmo mini-pedido não pode ser entregue duas vezes no mesmo dia"
	)

	# Diálogo contextual reage a chuva e inscritos
	var dlg_rain: Dictionary = sched_a.build_dialogue_payload(req_vid, "Lote 02", 1, 14.0, &"rain", 10, inv, day1_list)
	var dlg_fame: Dictionary = sched_a.build_dialogue_payload(req_vid, "Lote 02", 1, 20.0, &"clear", 300, inv, day1_list)
	var rain_txt: String = " ".join(dlg_rain["lines"] as Array)
	var fame_txt: String = " ".join(dlg_fame["lines"] as Array)
	check(rain_txt.to_lower().contains("chuv") or rain_txt.to_lower().contains("lona"), "Diálogo reage ao clima de chuva")
	check(fame_txt.contains("VibeTube") or fame_txt.contains("famoso"), "Diálogo reconhece crescimento no VibeTube")

	# Carinho no mascote (+12 Conforto com cooldown por período) e petisco
	needs.comfort = 50.0
	check(sched_a.pet_mascot(1, 8.0, needs) and is_equal_approx(needs.comfort, 62.0), "Carinho no mascote concede +12 Conforto")
	check(not sched_a.pet_mascot(1, 9.5, needs) and is_equal_approx(needs.comfort, 62.0), "Cooldown por período bloqueia spam de Conforto na manhã")
	check(sched_a.pet_mascot(1, 14.0, needs) and is_equal_approx(needs.comfort, 74.0), "Novo período (tarde) libera carinho novamente")
	inv.add_item(&"pet_treat", 1)
	check(sched_a.give_pet_treat(1, inv) == &"pet_treat", "Petisco ativa modo seguidor do dia")
	check(sched_a.is_pet_following_on_day(1) and not sched_a.is_pet_following_on_day(2), "Modo seguidor vale pelo dia atual")


func _test_waypoints_and_audio_pure() -> void:
	var layout := ValleyLayout.new()
	var wp := VisitorWaypoints.new(layout)
	var pois: Array[StringName] = [&"poco_da_nascente", &"ponte_do_riacho", &"prainha_do_riacho", &"mirante_da_serra", &"firepit"]
	var paths_ok: bool = true
	for lid: StringName in VisitorSchedule.ALL_LOT_IDS:
		var start_xz: Vector2 = wp.get_lot_hangout_xz(lid, layout)
		for poi: StringName in pois:
			var goal_xz: Vector2 = wp.get_node_pos(poi)
			var path: Array[Vector2] = wp.find_path(start_xz, goal_xz)
			if path.is_empty():
				paths_ok = false
			for pt: Vector2 in path:
				if is_nan(pt.x) or is_nan(pt.y):
					paths_ok = false
	check(paths_ok, "VisitorWaypoints calcula rotas válidas e sem NaN de todos os lotes para POIs e Fogueira")

	var bark_rand: AudioStreamRandomizer = SocialAudioBank.get_pet_bark_randomizer()
	check(bark_rand != null and bark_rand.streams_count == 3, "Latido do Pipoca possui 3 variações procedurais")
	for bi: int in bark_rand.streams_count:
		var bw: AudioStreamWAV = bark_rand.get_stream(bi) as AudioStreamWAV
		check(_wav_peak_db(bw) <= -6.0, "Latido #%d do Pipoca respeita pico <= -6 dB (%.1f dB)" % [bi, _wav_peak_db(bw)])
	var chime_wav: AudioStreamWAV = SocialAudioBank.get_social_reward_chime()
	check(chime_wav != null and _wav_peak_db(chime_wav) <= -6.0, "Chime social respeita pico <= -6 dB")


func _test_game_session_social_flow_and_shots() -> void:
	await wait_frames(1)
	var orphans_before: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))

	var session := GameSession.new()
	session.name = "SocialTestSession"
	main.add_child(session)
	session.build_session(false)
	session.lighting.paused = true
	session.weather.auto_cycle = false
	session.lighting.set_time(3, 8.0) # Dia 3 = Noite do Violão (Leo + 2 outros visitantes!)
	session.weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	await wait_physics_frames(3)
	session.player.activate_camera()

	var vm: VisitorCampManager = session.visitor_manager
	check(vm != null, "GameSession instancia VisitorCampManager")
	var visitors: Array[CampVisitorNPC] = vm.get_visitors()
	check(visitors.size() >= 2 and visitors.size() <= 3, "GameSession spawna 2–3 visitantes ativos (%d)" % visitors.size())
	check(vm.visitor_tents.size() == visitors.size(), "Cada visitante ativo monta sua barraca colorida no lote")

	# Orçamento de luzes: 0 OmniLight3D extras nas barracas visitantes
	var extra_lights: int = 0
	for tnode: Node3D in vm.visitor_tents:
		for ch: Node in tnode.get_children():
			if ch is OmniLight3D:
				extra_lights += 1
	check(extra_lights == 0, "Barracas visitantes usam lamparina emissiva sem OmniLight3D (obtido %d)" % extra_lights)

	# 1) Dupla proteção contra sobreposição de lotes (PlacementValidator + PROPS_LOW)
	var occ_lots: Array[StringName] = vm.get_occupied_lot_ids()
	var first_occ_lot: StringName = occ_lots[0]
	var occ_lot_dict: Dictionary = _find_lot(session.world.layout, first_occ_lot)
	var occ_pos: Vector2 = occ_lot_dict["pos"] as Vector2
	var occ_yaw: float = float(occ_lot_dict["yaw"])
	var res_occ: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		session.world.get_world_3d(), session.world.terrain, session.world.layout,
		occ_pos, occ_yaw, CampTent.FOOTPRINT_SIZE, [], occ_lots
	)
	check(not res_occ.valid and res_occ.reason.contains("ocupado por campista"), "PlacementValidator bloqueia lote ocupado (%s)" % res_occ.reason)
	var tent_xf: Dictionary = VisitorWaypoints.compute_lot_tent_transform(occ_lot_dict, session.world.terrain, session.world.get_world_3d().direct_space_state)
	var tent_xz := Vector2((tent_xf["pos"] as Vector3).x, (tent_xf["pos"] as Vector3).z)
	var res_collider: PlacementValidator.ValidationResult = PlacementValidator.validate_placement(
		session.world.get_world_3d(), session.world.terrain, session.world.layout,
		tent_xz, occ_yaw, CampStove.FOOTPRINT_SIZE
	)
	check(not res_collider.valid, "Colisor PROPS_LOW da barraca visitante também bloqueia sobreposição via intersect_shape")

	# Lote livre para o jogador montar barraca -> visitantes não invadem no dia seguinte!
	var player_lot_dict: Dictionary = {}
	for lot: Dictionary in session.world.layout.camp_lots:
		if not occ_lots.has(lot["id"] as StringName):
			player_lot_dict = lot
			break
	var player_lot_id: StringName = player_lot_dict["id"] as StringName
	var player_lot_pos: Vector2 = player_lot_dict["pos"] as Vector2
	check(session.camp_manager.place_at(&"tent", player_lot_pos, float(player_lot_dict["yaw"])), "Jogador monta barraca em lote livre (%s)" % String(player_lot_id))

	# Foto 1: Barraca colorida de visitante no lote
	var view_lot_b := Basis(Vector3.UP, occ_yaw)
	var lot_cam_off: Vector3 = view_lot_b * Vector3(2.4, 0.0, -5.8)
	var lcam_xz := Vector2(occ_pos.x + lot_cam_off.x, occ_pos.y + lot_cam_off.z)
	var look_to_lot: Vector2 = (occ_pos - lcam_xz).normalized()
	session.player.teleport_to(Vector3(lcam_xz.x, session.world.height_at(lcam_xz.x, lcam_xz.y) + 0.08, lcam_xz.y), atan2(-look_to_lot.x, -look_to_lot.y))
	session.player.set_view_mode(false, true)
	await wait_frames(4)
	await take_shot("social_01_visitor_tent_lot")

	# 2) Rotina nos 3 períodos (08:00, 14:00, 20:00) sem NaN, sem cair na água e preservando banco 3
	for check_hour: float in [8.0, 14.0, 20.0]:
		session.lighting.set_time(3, check_hour)
		await wait_physics_frames(4)
		var all_safe: bool = true
		for npc: CampVisitorNPC in vm.get_visitors():
			var p: Vector3 = npc.global_position
			if is_nan(p.x) or is_nan(p.y) or is_nan(p.z):
				all_safe = false
			var on_bridge: bool = session.world.layout.is_under_bridge_span(p.x, p.z, -1.5, 2.5)
			if not on_bridge and session.world.layout.water_distance(p.x, p.z) <= 0.0:
				all_safe = false
		check(all_safe, "Todos os visitantes em posição segura (sem NaN / fora da água) às %02d:00" % int(check_hour))

	# Às 20:00 na Noite do Violão: Leo toca violão, visitantes sentam nos bancos 0..2 e banco 3 fica livre pro jogador!
	var leo: CampVisitorNPC = vm.get_visitor(&"leo")
	check(leo != null and leo.holding_guitar, "Leo do Violão toca violão na Fogueira Coletiva à noite")
	var fire_benches: Array[RelaxSpot] = []
	for rs: RelaxSpot in session.world.village.relax_spots:
		if rs.spot_kind == &"fire_bench":
			fire_benches.append(rs)
	check(fire_benches.size() == 4, "Fogueira Coletiva possui 4 bancos")
	check(
		fire_benches[3].occupant == null and fire_benches[3].can_interact(session.player),
		"Pelo menos 1 banco da Fogueira Coletiva (banco 3) permanece sempre reservado livre para o jogador!"
	)

	# Foto 2: Campistas reunidos na Fogueira Coletiva à noite (com violão e banco livre para o jogador!)
	var fp_pos := Vector3(-18.5, ValleyLayout.CONVIVENCIA_Y, 20.5)
	var fp_cam := Vector3(-15.2, ValleyLayout.CONVIVENCIA_Y + 0.08, 25.4)
	var fp_dir := Vector2(fp_pos.x - fp_cam.x, fp_pos.z - fp_cam.z).normalized()
	session.player.teleport_to(fp_cam, atan2(-fp_dir.x, -fp_dir.y))
	session.player.set_view_mode(false, true)
	await wait_frames(4)
	await take_shot("social_02_firepit_night")

	# VibeTube captura camping_community ao enquadrar campistas na fogueira!
	var clip_comm: ClipData = session.clip_capture.capture_clip()
	check(clip_comm.tags.has(&"camping_community"), "ClipCapture detecta tag camping_community enquadrando visitantes")

	# 3) Reação à campainha da bike (< 14 m -> aceno + fala)
	session.lighting.set_time(3, 14.0)
	await wait_physics_frames(3)
	var target_npc: CampVisitorNPC = vm.get_visitors()[0]
	var near_bike: Vector3 = target_npc.global_position + Vector3(2.4, 0.0, 4.4)
	near_bike.y = session.world.height_at(near_bike.x, near_bike.z) + 0.06
	var bike_to_npc: Vector2 = Vector2(target_npc.global_position.x - near_bike.x, target_npc.global_position.z - near_bike.z).normalized()
	var bike_yaw: float = atan2(-bike_to_npc.x, -bike_to_npc.y)
	session.bike.global_position = near_bike
	session.bike.global_rotation = Vector3(0.0, bike_yaw, 0.0)
	session.bike.reset_physics_interpolation()
	session.player.teleport_to(near_bike, bike_yaw)
	session.player.mount_bike(session.bike)
	session.player.set_view_mode(true, true)
	session.bike.ring_bell()
	await wait_physics_frames(10)
	check(target_npc.is_waving() and target_npc.bell_wave_count >= 1, "Campainha da bike (< 14 m) dispara aceno procedural no visitante")
	await take_shot("social_03_bike_bell_wave")
	session.player.dismount_bike()
	await wait_physics_frames(2)

	# 4) Diálogo + entrega do mini-pedido espontâneo
	var req_today: Dictionary = vm.schedule.get_daily_mini_request(3, vm.visitor_assignments)
	var req_npc: CampVisitorNPC = vm.get_visitor(req_today["visitor_id"] as StringName)
	check(req_npc != null and req_npc.has_pending_request, "Visitante do pedido do dia exibe flag has_pending_request")
	session.player.inventory.add_item(req_today["item_id"] as StringName, int(req_today["qty"]))
	var m_before: int = session.player.needs.money
	var s_before: int = session.clip_capture.simulator.subscribers
	req_npc.interact(session.player)
	await wait_frames(2)
	check(vm.dialogue_ui.is_open(), "Interagir [E] com visitante abre SocialDialogueUI")
	await take_shot("social_05_dialogue_ui")
	var del_res: Dictionary = vm.deliver_visitor_request(req_npc.visitor_id)
	check(bool(del_res.get("ok", false)), "Entrega do mini-pedido via VisitorCampManager conclui com sucesso")
	check(session.player.needs.money > m_before and session.clip_capture.simulator.subscribers > s_before, "Mini-pedido credita dinheiro e inscritos imediatos")
	vm.dialogue_ui.close_menu()

	# 5) Mascote Pipoca (Cantina, carinho +12 Conforto, petisco + follow + VibeTube camp_pet + retorno seguro > 26 m)
	var pet: CampPet = vm.camp_pet
	check(pet != null and pet.state == CampPet.PetState.LOUNGE_CANTINA, "Pipoca inicia relaxando perto da Cantina")
	var pet_cam := pet.global_position + Vector3(2.2, 0.0, -2.0)
	pet_cam.y = session.world.height_at(pet_cam.x, pet_cam.z) + 0.08
	var pet_dir := Vector2(pet.global_position.x - pet_cam.x, pet.global_position.z - pet_cam.z).normalized()
	session.player.teleport_to(pet_cam, atan2(-pet_dir.x, -pet_dir.y))
	session.player.set_view_mode(false, true)
	await wait_frames(4)
	await take_shot("social_04_pipoca_cantina")

	session.player.needs.comfort = 52.0
	check(vm.pet_camp_mascot(), "Carinho no Pipoca restaura Conforto")
	check_near(session.player.needs.comfort, 64.0, 0.2, "Carinho no Pipoca soma +12 Conforto")
	check(pet.is_heart_visible(), "Carinho no Pipoca exibe coraçãozinho flutuante")

	# Clipe com Pipoca enquadrado -> tag camp_pet + comentários apaixonados!
	var clip_pet: ClipData = session.clip_capture.capture_clip()
	check(clip_pet.tags.has(&"camp_pet"), "ClipCapture detecta tag camp_pet enquadrando Pipoca")
	var cgen := VibeTubeComments.new()
	var vid_pet := VideoData.new()
	vid_pet.video_id = &"vid_pet"
	vid_pet.tags = [&"camp_pet", &"camping_community"]
	vid_pet.target_views = 1200
	var pet_cms: Array[Dictionary] = cgen.generate_comments(vid_pet, make_rng(7711), 0.9, {})
	var has_pet_cm: bool = false
	for cm: Dictionary in pet_cms:
		if String(cm.get("tag", "")) == "camp_pet":
			has_pet_cm = true
			break
	check(has_pet_cm, "VibeTubeComments gera comentário apaixonado pelo Pipoca (camp_pet)")

	# Compra Petisco na Cantina ($12) e dá ao Pipoca -> entra em FOLLOW_PLAYER!
	session.player.needs.money = 100
	check(session.village_manager.buy_shop_item(&"pet_treat"), "Cantina vende Petisco pro Pipoca (pet_treat) por $ 12")
	check(session.player.needs.money == 88, "Petisco debita exatamente $ 12")
	check(vm.give_treat_to_mascot() == &"pet_treat", "Dar petisco ativa companhia do Pipoca pelo dia")
	check(pet.is_following_today, "Pipoca entra em modo FOLLOW_PLAYER")

	var walk_target := Vector3(-8.0, session.world.height_at(-8.0, 44.0) + 0.08, 44.0)
	session.player.teleport_to(walk_target, 0.0)
	var pet_dist_before: float = pet.global_position.distance_to(walk_target)
	for _f: int in 45:
		await wait_physics_frames(1)
	var pet_dist_after: float = pet.global_position.distance_to(walk_target)
	check(pet_dist_after < pet_dist_before - 1.5, "Pipoca trota seguindo o jogador (%.1f m -> %.1f m)" % [pet_dist_before, pet_dist_after])
	check(session.world.layout.water_distance(pet.global_position.x, pet.global_position.z) > 0.0, "Pipoca segue em solo seco fora da água")

	# Save / Load preservando estado social e evitando lote do jogador
	var save_path: String = temp_user_path("test_social_session", "json")
	check(session.save_session(save_path) == OK, "Save da sessão social retorna OK")
	var loaded_dict: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
	check(loaded_dict.has("social"), "SaveSystem preserva chave 'social'")
	session.apply_saved_state(loaded_dict)
	await wait_physics_frames(3)
	check(not vm.is_lot_occupied_by_visitor(player_lot_id), "Reload mantém lote do jogador 100%% livre de visitantes")
	check(vm.schedule.is_request_fulfilled(3), "Reload preserva mini-pedido concluído")
	check(vm.camp_pet.is_following_today, "Reload preserva Pipoca seguindo no mesmo dia")

	# Se jogador corre > 26 m longe (ex. na bike), Pipoca volta em segurança à Cantina!
	session.player.teleport_to(Vector3(60.0, session.world.height_at(60.0, 28.0) + 0.08, 28.0), 0.0)
	await wait_physics_frames(4)
	check(not vm.camp_pet.is_following_today and vm.camp_pet.state == CampPet.PetState.LOUNGE_CANTINA, "Pipoca retorna à Cantina quando jogador afasta > 26 m")

	# Troca de dia (Dia 4) limpa visitantes antigos sem órfãos e continua respeitando lote do jogador
	Events.day_started.emit(4, &"")
	await wait_physics_frames(3)
	check(not vm.is_lot_occupied_by_visitor(player_lot_id), "Dia 4 continua respeitando lote com barraca do jogador")

	# Retrocompatibilidade com save legado sem 'social'
	var legacy_state: Dictionary[String, Variant] = SaveSystem.sanitize_state({"version": 1, "day": 2, "money": 95})
	check(not legacy_state.has("social"), "Save legado sem chave 'social' carrega sem injetar dados extras")

	# Desmontagem limpa com 0 órfãos
	session.queue_free()
	await wait_frames(4)
	var orphans_after: int = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(
		orphans_after == orphans_before,
		"GameSession com VisitorCampManager encerra com 0 órfãos (antes=%d, depois=%d)" % [orphans_before, orphans_after]
	)


func _find_lot(layout: ValleyLayout, lot_id: StringName) -> Dictionary:
	for lot: Dictionary in layout.camp_lots:
		if (lot["id"] as StringName) == lot_id:
			return lot
	return {}


func _wav_peak_db(wav: AudioStreamWAV) -> float:
	if wav == null or wav.data.is_empty():
		return -200.0
	var max_abs: float = 0.00001
	var count: int = wav.data.size() / 2
	for i: int in count:
		var lo: int = wav.data[i * 2]
		var hi: int = wav.data[i * 2 + 1]
		var val: int = lo | (hi << 8)
		if val >= 32768:
			val -= 65536
		max_abs = maxf(max_abs, absf(float(val) / 32768.0))
	return linear_to_db(max_abs)
