extends TestRunner
## Valida Issue #11: WeatherForecast, CampingSchedule, desconto da Cantina, NomadJournal,
## integração no WeatherSystem/GameSession, painel do celular e Portão de Saída (--progression-test).


func run() -> void:
	_test_camping_schedule_rules()
	_test_weather_forecast_30_days_and_stargazing()
	_test_shop_discount_pure()
	_test_nomad_journal_idempotency_and_goal()
	_test_journal_audio_chime()
	await _test_game_session_flow_and_ui()
	finish()


func _test_camping_schedule_rules() -> void:
	check(CampingSchedule.get_event_for_day(1) == CampingSchedule.EVENT_NONE, "Dia 1 sem evento especial")
	check(CampingSchedule.get_event_for_day(3) == CampingSchedule.GUITAR_NIGHT, "Dia 3 é Noite do Violão")
	check(CampingSchedule.get_event_for_day(10) == CampingSchedule.GUITAR_NIGHT, "Dia 10 repete Noite do Violão (ciclo 7)")
	check(CampingSchedule.get_event_for_day(5) == CampingSchedule.CANTINA_MARKET, "Dia 5 é Feirinha da Cantina")
	check(CampingSchedule.get_event_for_day(12) == CampingSchedule.CANTINA_MARKET, "Dia 12 repete Feirinha da Cantina")
	check(CampingSchedule.get_event_for_day(6) == CampingSchedule.STARGAZING_NIGHT, "Dia 6 é Noite de Estrelas Cadentes")
	check(CampingSchedule.get_event_for_day(13) == CampingSchedule.STARGAZING_NIGHT, "Dia 13 repete Estrelas Cadentes")

	check_near(CampingSchedule.get_price_multiplier(5), 0.8, 0.001, "Feirinha aplica multiplicador 0.8 (-20%)")
	check_near(CampingSchedule.get_price_multiplier(1), 1.0, 0.001, "Dia comum mantém multiplicador 1.0")
	check(CampingSchedule.get_upcoming_schedule(1, 7).size() == 7, "Agenda semanal retorna exatamente 7 dias")


func _test_weather_forecast_30_days_and_stargazing() -> void:
	var fa := WeatherForecast.new(123456)
	var fb := WeatherForecast.new(123456)
	var fc := WeatherForecast.new(654321)

	var all_equal: bool = true
	var any_diff_seed: bool = false
	var rain_days: int = 0
	var stargazing_clear_ok: bool = true
	var rain_prev_ok: bool = true

	for d: int in range(1, 31):
		var pa: Dictionary = fa.get_day_plan(d)
		var pb: Dictionary = fb.get_day_plan(d)
		var pc: Dictionary = fc.get_day_plan(d)
		if (
			int(pa["morning"]) != int(pb["morning"])
			or int(pa["afternoon"]) != int(pb["afternoon"])
			or int(pa["night"]) != int(pb["night"])
		):
			all_equal = false
		if (
			int(pa["morning"]) != int(pc["morning"])
			or int(pa["afternoon"]) != int(pc["afternoon"])
			or int(pa["night"]) != int(pc["night"])
		):
			any_diff_seed = true
		if fa.has_rain_on_day(d):
			rain_days += 1
		if CampingSchedule.is_stargazing_night(d):
			if int(pa["night"]) != WeatherSystem.WeatherKind.CLEAR or int(pc["night"]) != WeatherSystem.WeatherKind.CLEAR:
				stargazing_clear_ok = false
		if d > 1 and fa.had_rain_previous_day(d) != fa.has_rain_on_day(d - 1):
			rain_prev_ok = false

	check(all_equal, "WeatherForecast 100%% determinístico ao longo de 30 dias com seed fixa")
	check(any_diff_seed, "Seeds diferentes geram previsões distintas")
	check(rain_days >= 2 and rain_days <= 28, "Distribuição realista de dias com chuva em 30 dias (%d/30)" % rain_days)
	check(stargazing_clear_ok, "Noite de Estrelas Cadentes força bloco da noite para CLEAR em todas as seeds")
	check(rain_prev_ok, "had_rain_previous_day(d) espelha exatamente o dia anterior")
	check(
		fa.weather_for(7, 2.0) == fa.weather_for(6, 22.0),
		"Madrugada (02:00) continua o bloco noturno do dia anterior sem salto à meia-noite"
	)
	check(not fa.format_summary(1).is_empty(), "format_summary(1) gera texto legível")


func _test_shop_discount_pure() -> void:
	var shop := ShopSystem.new()
	var item: ItemData = shop.get_item(&"ramen_pack")
	check(item != null, "Catálogo da loja contém ramen_pack")
	check(shop.get_effective_price(item, 1.0) == 12, "Preço normal do Lámen é $ 12")
	check(shop.get_effective_price(item, 0.8) == 10, "Preço com 20% de desconto da Feirinha é $ 10")

	var inv := Inventory.new()
	var needs := NeedsSimulator.new()
	needs.money = 10
	check(not shop.buy_item(&"ramen_pack", inv, needs, 1.0), "Sem desconto, $ 10 não compra Lámen de $ 12")
	check(shop.buy_item(&"ramen_pack", inv, needs, 0.8), "Na Feirinha (-20%), $ 10 compra Lámen")
	check(needs.money == 0 and inv.get_count(&"ramen_pack") == 1, "Compra com desconto debita exatamente $ 10")


func _test_nomad_journal_idempotency_and_goal() -> void:
	var j := NomadJournal.new()
	check(j.discover_spot(&"poco_da_nascente"), "1ª descoberta de spot retorna true")
	check(not j.discover_spot(&"poco_da_nascente"), "Descoberta repetida retorna false (idempotente)")
	check(j.record_spot_condition(&"poco_da_nascente", &"clear"), "1º selo Sol retorna true")
	check(not j.record_spot_condition(&"poco_da_nascente", &"clear"), "Selo Sol repetido retorna false")
	check(j.record_spot_condition(&"poco_da_nascente", &"rain"), "Selo Chuva retorna true")
	check(j.record_spot_condition(&"poco_da_nascente", &"night"), "Selo Noite retorna true")

	check(j.record_night_sound(&"owl_call"), "1º som noturno retorna true")
	check(not j.record_night_sound(&"owl_call"), "Som noturno repetido retorna false")
	check(j.record_recipe_cooked(&"hot_ramen"), "1ª receita cozinhada retorna true")
	check(not j.record_recipe_cooked(&"hot_ramen"), "Receita repetida retorna false")
	check(j.record_lot_slept(&"lote_01"), "1º lote dormido retorna true")
	check(not j.record_lot_slept(&"lote_01"), "Lote repetido retorna false")

	# Meta da Fase 1: precisa (1000 inscritos OU $450) E 3 pontos cênicos E 2 noites
	j.discover_spot(&"ponte_do_riacho")
	check(not bool(j.evaluate_phase1_goal(1500, 600)["completed"]), "Falta 3º ponto cênico e 2ª noite para meta")
	j.discover_spot(&"mirante_da_serra")
	j.record_night_slept()
	check(not bool(j.evaluate_phase1_goal(1500, 600)["completed"]), "Falta 2ª noite dormida para meta")
	j.record_night_slept()
	check(not bool(j.evaluate_phase1_goal(120, 200)["completed"]), "Sem 1000 inscritos nem $450 não completa meta")
	check(bool(j.evaluate_phase1_goal(1000, 50)["completed"]), "1000 inscritos + 3 spots + 2 noites completa meta")
	check(bool(j.evaluate_phase1_goal(10, 450)["completed"]), "$ 450 + 3 spots + 2 noites completa meta")

	# 100% de conclusão ao desbloquear todos os 35 selos base
	for sid: StringName in NomadJournal.SPOT_IDS:
		j.discover_spot(sid)
		for cond: StringName in NomadJournal.SPOT_CONDITION_IDS:
			j.record_spot_condition(sid, cond)
	for snd: StringName in NomadJournal.NIGHT_SOUND_IDS:
		j.record_night_sound(snd)
	for rec: StringName in NomadJournal.RECIPE_IDS:
		j.record_recipe_cooked(rec)
	for lot_id: StringName in NomadJournal.LOT_IDS:
		j.record_lot_slept(lot_id)
	for fid: StringName in NomadJournal.FISH_IDS:
		j.record_fish_caught(fid, 25.0)
	check_near(j.completion_ratio(), 1.0, 0.001, "Desbloquear todos os selos leva completion_ratio() a 1.0")


func _test_journal_audio_chime() -> void:
	var chime: AudioStreamWAV = ProceduralAudioBank.get_journal_chime_stream()
	check(chime != null and chime.data.size() > 1000, "Som suave de selo no Diário sintetizado em RAM")


func _test_game_session_flow_and_ui() -> void:
	var session := GameSession.new()
	session.name = "ProgressionSession"
	main.add_child(session)
	session.build_session(false)
	session.lighting.paused = true

	await wait_physics_frames(3)
	session.player.activate_camera()

	var unlock_events: Array[String] = []
	var day_events: Array[int] = []
	var on_unlock := func(_cat: StringName, _eid: StringName, dname: String) -> void:
		unlock_events.append(dname)
	var on_day := func(d: int, _ev: StringName) -> void:
		day_events.append(d)
	Events.journal_entry_unlocked.connect(on_unlock)
	Events.day_started.connect(on_day)

	# 1) WeatherSystem com auto_cycle=true segue WeatherForecast ao mudar bloco/dia
	session.weather.set_forecast_seed(54321)
	session.lighting.set_time(6, 22.0) # Noite de Estrelas Cadentes
	await wait_frames(2)
	check(
		session.weather.current_weather == WeatherSystem.WeatherKind.CLEAR,
		"WeatherSystem segue WeatherForecast e garante noite limpa em Estrelas Cadentes"
	)

	# 2) Descoberta + 3 condições de clipe no Poço da Nascente + som raro
	session.weather.auto_cycle = false
	var lake_pos := Vector3(1.5, session.world.height_at(1.5, -51.0) + 0.08, -51.0)
	session.player.teleport_to(lake_pos, 0.0)

	session.lighting.set_time(1, 12.0)
	session.weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	session.clip_capture.capture_clip()

	session.lighting.set_time(1, 14.0)
	session.weather.set_weather(WeatherSystem.WeatherKind.RAIN, true)
	session.clip_capture.capture_clip()

	session.lighting.set_time(1, 22.5)
	session.weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	session.ambience.trigger_rare_event_now(&"branch_snap", lake_pos + Vector3(0.0, 0.0, 18.0))
	session.clip_capture.capture_clip()

	check(
		session.journal.has_spot_condition(&"poco_da_nascente", &"clear")
		and session.journal.has_spot_condition(&"poco_da_nascente", &"rain")
		and session.journal.has_spot_condition(&"poco_da_nascente", &"night"),
		"Clipes em Sol/Chuva/Noite registram as 3 condições no NomadJournal"
	)
	check(session.journal.night_sounds_heard.has(&"branch_snap"), "Clipe com som raro registra Caça Sonora no Diário")

	# Repetir o mesmo clipe não dispara toast duplicado
	var unlocks_before_dup: int = unlock_events.size()
	session.clip_capture.capture_clip()
	check(unlock_events.size() == unlocks_before_dup, "Clipe repetido não reemite journal_entry_unlocked")

	# 3) Som raro ouvido dentro de abrigo + cozinhar receita + dormir no Lote 01
	var lot1: Dictionary = session.world.layout.camp_lots[0]
	var lot1_pos: Vector2 = lot1["pos"]
	var lot1_yaw: float = float(lot1["yaw"])
	var b := Basis(Vector3.UP, lot1_yaw)
	var tent_off: Vector3 = b * Vector3(0.0, 0.0, 0.55)
	var stove_off: Vector3 = b * Vector3(0.0, 0.0, -1.75)
	var tent_xz := Vector2(lot1_pos.x + tent_off.x, lot1_pos.y + tent_off.z)
	var stove_xz := Vector2(lot1_pos.x + stove_off.x, lot1_pos.y + stove_off.z)

	check(session.camp_manager.place_at(&"tent", tent_xz, lot1_yaw), "Monta barraca no Lote 01")
	check(session.camp_manager.place_at(&"camp_stove", stove_xz, lot1_yaw), "Monta fogareiro no Lote 01")
	check(session.camp_manager.cook_recipe(&"hot_ramen"), "Cozinha Lámen Quente")
	check(session.journal.recipes_cooked.has(&"hot_ramen"), "Receita cozinhada registrada no Diário")

	session.camp_manager.enter_tent_shelter(session.camp_manager.active_tent)
	Events.rare_night_event_triggered.emit(&"owl_call", session.player.global_position + Vector3(0.0, 0.0, 16.0))
	check(session.journal.night_sounds_heard.has(&"owl_call"), "Som noturno ouvido dentro do abrigo registra no Diário")

	session.weather.auto_cycle = true
	session.lighting.set_time(1, 23.0)
	session.camp_manager.sleep_until_morning(1.0)
	session.camp_manager.exit_shelter()
	check(session.journal.lots_slept.has(&"lote_01"), "Dormir no Lote 01 registra lote no Diário")
	check(day_events.has(2), "Dormir até amanhecer emite Events.day_started para Dia 2")

	# 4) Desconto real da Feirinha da Cantina no Dia 5 + captura visual na Feirinha
	session.lighting.set_time(5, 10.0)
	session.player.teleport_to(Vector3(-12.0, ValleyLayout.VILLAGE_Y + 0.08, 56.0), deg_to_rad(25.0))
	session.player.set_view_mode(true)
	await wait_frames(2)
	check_near(session.village_manager.get_shop_price_multiplier(), 0.8, 0.001, "Dia 5 aplica 0.8 na VillageManager")
	var money_before_fair: int = session.player.needs.money
	check(session.village_manager.buy_shop_item(&"ramen_pack"), "Compra na Cantina no Dia 5 funciona")
	check(session.player.needs.money == money_before_fair - 10, "Cantina cobra $ 10 (20% off) na Feirinha")

	session.village_ui.open_market(&"buy")
	await wait_frames(3)
	await take_shot("progression_02_cantina_feirinha")
	session.player.inventory.add_item(&"forest_mushroom", 2)
	session.player.inventory.add_item(&"wild_berry", 3)
	session.village_ui.open_market(&"sell")
	await wait_frames(3)
	await take_shot("progression_07_cantina_vender")
	session.village_ui.close_menu()

	# 5) Descobrir mais 2 pontos cênicos + 2ª noite + $ 450 -> Portão de Saída pronto!
	session.journal.discover_spot(&"ponte_do_riacho")
	session.journal.discover_spot(&"mirante_da_serra")
	session.camp_manager.sleep_until_morning(1.0)
	session.player.needs.money = 480

	# 6) Capturas visuais (1280x720 e 1920x1080) e validação de UI modular
	await wait_frames(3)

	session.vibetube_ui.open_journal()
	await wait_frames(3)
	await take_shot("progression_01_phone_journal_720p")
	session.vibetube_ui.close_all()

	session.village_ui.open_job_board()
	await wait_frames(3)
	await take_shot("progression_03_mural_agenda")
	session.village_ui.close_menu()

	session.village_manager._on_station_activated(&"exit_gate", session.player)
	await wait_frames(3)
	check(
		session.journal.milestones.has(NomadJournal.PHASE1_GOAL_MILESTONE_ID),
		"Ativar Portão de Saída com meta cumprida desbloqueia selo especial no Diário"
	)
	await take_shot("progression_04_exit_gate_ready_720p")
	session.village_ui.close_menu()

	if not is_headless and not shots_dir.is_empty():
		var prev_size: Vector2i = DisplayServer.window_get_size()
		DisplayServer.window_set_size(Vector2i(1920, 1080))
		session.vibetube_ui.open_journal()
		await wait_frames(4)
		await take_shot("progression_05_phone_journal_1080p")
		session.vibetube_ui.close_all()

		session.village_ui.open_exit_gate()
		await wait_frames(4)
		await take_shot("progression_06_exit_gate_1080p")
		session.village_ui.close_menu()
		DisplayServer.window_set_size(prev_size)
		await wait_frames(2)

	# 7) Round-trip de save completo da GameSession preservando journal + forecast_seed
	var save_path: String = temp_user_path("test_prog_session", "json")
	check(session.save_session(save_path) == OK, "Save completo da GameSession com journal retorna OK")
	session.journal.clear()
	session.weather.set_forecast_seed(11111)
	var reloaded: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
	session.apply_saved_state(reloaded)
	check(
		session.journal.has_spot_condition(&"poco_da_nascente", &"rain")
		and session.journal.lots_slept.has(&"lote_01")
		and session.journal.recipes_cooked.has(&"hot_ramen"),
		"Reload da GameSession restaura todo o NomadJournal"
	)
	check(session.weather.forecast.base_seed == 54321, "Reload da GameSession restaura forecast_seed")

	Events.journal_entry_unlocked.disconnect(on_unlock)
	Events.day_started.disconnect(on_day)

	session.queue_free()
	await wait_frames(3)
