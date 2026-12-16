extends TestRunner
## Valida VibeTube 2.0: simulador (estilos/tendências/pedidos/comentários/marcos),
## enquadramento real (dot + raycast WORLD_SOLID), thumbnails LRU, foco de título e UI (--vibetube-test).

const VALLEY_WORLD_SCENE: PackedScene = preload("res://scenes/world/valley_world.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/game_hud.tscn")
const VT_UI_SCENE: PackedScene = preload("res://scenes/ui/vibetube_ui.tscn")


func run() -> void:
	_test_100_probabilistic_simulations()
	_test_styles_and_trends_statistics()
	_test_trends_comments_and_milestones()
	_test_thumbnail_cache_lru_and_headless()
	await _test_full_capture_publish_payout_flow()
	await TripodEconomyChecks.run_all(self, main)
	finish()


func _test_100_probabilistic_simulations() -> void:
	var sim_a := VibeTubeSimulator.new(424242)
	var sim_b := VibeTubeSimulator.new(424242)

	var low_clips: Array[ClipData] = [
		_make_clip(&"c1", [&"nature_walk"], 12.0, false),
		_make_clip(&"c2", [&"road_trip"], 12.0, false),
	]
	var high_clips: Array[ClipData] = [
		_make_clip(&"h1", [&"lake", &"golden_hour"], 38.0, false),
		_make_clip(&"h2", [&"camp_tent", &"campfire_cooking", &"rain"], 42.0, false),
		_make_clip(&"h3", [&"cozy_shelter_rain", &"rare_night_moment", &"owl_call"], 55.0, true),
	]

	var low_virals: int = 0
	var high_virals: int = 0
	var min_conv: float = 1.0
	var max_conv: float = 0.0
	var high_views_low_subs: bool = false
	var all_videos: Array[VideoData] = []
	var deterministic_ok: bool = true

	for i: int in 100:
		var score_low: float = sim_a.compute_video_score(low_clips, 1.0)
		var score_high: float = sim_a.compute_video_score(high_clips, 1.15)
		var v_low_a: VideoData = sim_a.simulate_video_metrics("Low %d" % i, low_clips, score_low, i + 1)
		var v_low_b: VideoData = sim_b.simulate_video_metrics("Low %d" % i, low_clips, score_low, i + 1)
		var v_high_a: VideoData = sim_a.simulate_video_metrics("High %d" % i, high_clips, score_high, i + 1)
		var v_high_b: VideoData = sim_b.simulate_video_metrics("High %d" % i, high_clips, score_high, i + 1)

		if (
			v_low_a.target_views != v_low_b.target_views
			or v_low_a.target_subscribers != v_low_b.target_subscribers
			or v_high_a.target_views != v_high_b.target_views
			or v_high_a.target_subscribers != v_high_b.target_subscribers
		):
			deterministic_ok = false

		for v: VideoData in [v_low_a, v_high_a]:
			check(
				not is_nan(v.video_score) and not is_nan(v.conversion_rate) and v.target_views > 0 and v.target_subscribers > 0,
				"Simulação %s sem NaN e com valores positivos" % String(v.video_id)
			)
			min_conv = minf(min_conv, v.conversion_rate)
			max_conv = maxf(max_conv, v.conversion_rate)
			all_videos.append(v)

		if v_low_a.went_viral:
			low_virals += 1
		if v_high_a.went_viral:
			high_virals += 1

	for i: int in all_videos.size():
		if high_views_low_subs:
			break
		var va: VideoData = all_videos[i]
		for j: int in range(i + 1, all_videos.size()):
			var vb: VideoData = all_videos[j]
			if va.target_views >= vb.target_views * 2 and va.target_subscribers < vb.target_subscribers:
				high_views_low_subs = true
				break

	check(deterministic_ok, "100 simulações 100%% determinísticas com seed fixa")
	check(
		high_virals > low_virals + 20,
		"Score alto viraliza muito mais que score baixo (high=%d/100 vs low=%d/100)" % [high_virals, low_virals]
	)
	check(
		min_conv <= 0.004 and max_conv >= 0.030,
		"Conversão views->inscritos possui variância realista (min=%.2f%%, max=%.2f%%)" % [
			min_conv * 100.0, max_conv * 100.0
		]
	)
	check(
		high_views_low_subs,
		"Modelo gera cenários realistas onde vídeo com mais views converte menos inscritos que vídeo nichado"
	)


func _test_styles_and_trends_statistics() -> void:
	var clips: Array[ClipData] = [
		_make_clip(&"s1", [&"cozy_shelter_rain", &"rain"], 32.0, false),
		_make_clip(&"s2", [&"campfire_cooking", &"night_vibe"], 30.0, false),
	]
	var sim_bal := VibeTubeSimulator.new(777888)
	var sim_asmr := VibeTubeSimulator.new(777888)
	var sim_adv := VibeTubeSimulator.new(777888)
	var sim_trend := VibeTubeSimulator.new(777888)

	var bal_conv_sum: float = 0.0
	var asmr_conv_sum: float = 0.0
	var adv_conv_sum: float = 0.0
	var bal_virals: int = 0
	var adv_virals: int = 0
	var trend_virals: int = 0
	var asmr_views_sum: int = 0
	var adv_views_sum: int = 0

	var rounds: int = 100
	for i: int in rounds:
		var score: float = sim_bal.compute_video_score(clips, 1.0)
		var vb: VideoData = sim_bal.simulate_video_metrics("B %d" % i, clips, score, 1, VibeTubeSimulator.STYLE_BALANCED)
		var va: VideoData = sim_asmr.simulate_video_metrics("A %d" % i, clips, score, 1, VibeTubeSimulator.STYLE_ASMR)
		var vd: VideoData = sim_adv.simulate_video_metrics("D %d" % i, clips, score, 1, VibeTubeSimulator.STYLE_ADVENTURE)
		var vt: VideoData = sim_trend.simulate_video_metrics(
			"T %d" % i, clips, score, 1, VibeTubeSimulator.STYLE_BALANCED, &"cozy_shelter_rain"
		)

		bal_conv_sum += vb.conversion_rate
		asmr_conv_sum += va.conversion_rate
		adv_conv_sum += vd.conversion_rate
		asmr_views_sum += va.target_views
		adv_views_sum += vd.target_views
		if vb.went_viral:
			bal_virals += 1
		if vd.went_viral:
			adv_virals += 1
		if vt.went_viral:
			trend_virals += 1
		check(vt.matched_trend, "Vídeo com tag em alta marca matched_trend = true")

	var bal_avg_c: float = bal_conv_sum / float(rounds)
	var asmr_avg_c: float = asmr_conv_sum / float(rounds)
	var adv_avg_c: float = adv_conv_sum / float(rounds)

	check(
		asmr_avg_c > bal_avg_c * 1.5 and asmr_avg_c > adv_avg_c * 2.5,
		"ASMR converte muito mais inscritos/view (ASMR=%.2f%%, Vlog=%.2f%%, Aventura=%.2f%%)" % [
			asmr_avg_c * 100.0, bal_avg_c * 100.0, adv_avg_c * 100.0
		]
	)
	check(
		adv_views_sum > asmr_views_sum * 2 and adv_virals > bal_virals,
		"Aventura viraliza mais e gera mais views (Aventura=%d virais vs Vlog=%d)" % [adv_virals, bal_virals]
	)
	check(
		trend_virals > bal_virals,
		"Tema Em Alta aumenta taxa de viralização (Em Alta=%d vs Base=%d)" % [trend_virals, bal_virals]
	)


func _test_trends_comments_and_milestones() -> void:
	# 1) Determinismo de Tendências e Pedidos
	var tr_a := VibeTubeTrends.new(551122)
	var tr_b := VibeTubeTrends.new(551122)
	var tr_c := VibeTubeTrends.new(998877)
	var trends_det_ok: bool = true
	var any_diff: bool = false
	for d: int in range(1, 21):
		var ta: Dictionary = tr_a.get_daily_trend(d)
		var tb: Dictionary = tr_b.get_daily_trend(d)
		var tc: Dictionary = tr_c.get_daily_trend(d)
		var ra: Dictionary = tr_a.get_daily_request(d)
		var rb: Dictionary = tr_b.get_daily_request(d)
		if ta["id"] != tb["id"] or ra["id"] != rb["id"]:
			trends_det_ok = false
		if ta["id"] != tc["id"]:
			any_diff = true
	check(trends_det_ok, "VibeTubeTrends 100%% determinístico com seed fixa")
	check(any_diff, "Seeds diferentes em VibeTubeTrends geram sorteios distintos")

	# 2) Comentários reativos + zero duplicatas
	var cgen := VibeTubeComments.new()
	var rng := make_rng(13579)
	var vid := VideoData.new()
	vid.video_id = &"vid_cm"
	vid.tags = [&"rare_night_moment", &"cozy_shelter_rain", &"campfire_cooking"]
	vid.target_views = 1500
	vid.went_viral = true
	vid.fulfilled_request = true
	var req_sample: Dictionary = tr_a.get_daily_request(1)
	var cms: Array[Dictionary] = cgen.generate_comments(vid, rng, 0.25, req_sample)
	check(cms.size() >= 3 and cms.size() <= 5, "Comentários geram de 3 a 5 itens (%d)" % cms.size())

	var seen_txt: Array[String] = []
	var has_low_comfort: bool = false
	var has_rare_or_rain: bool = false
	var has_request_thanks: bool = false
	var no_dup_txt: bool = true
	for cm: Dictionary in cms:
		var txt: String = String(cm.get("text", ""))
		var tag_str: String = String(cm.get("tag", ""))
		if seen_txt.has(txt):
			no_dup_txt = false
		seen_txt.append(txt)
		if tag_str == "low_comfort":
			has_low_comfort = true
		if tag_str == "rare_night_moment" or tag_str == "cozy_shelter_rain":
			has_rare_or_rain = true
		if tag_str == "request":
			has_request_thanks = true
	check(no_dup_txt, "Comentários do mesmo vídeo nunca repetem texto")
	check(has_low_comfort, "Conforto < 40%% gera comentário reativo sobre cansaço/comida")
	check(has_rare_or_rain, "Tags de evento raro/chuva geram comentários coerentes")
	check(has_request_thanks, "Pedido de inscrito atendido gera comentário agradecido")

	var star_vid := VideoData.new()
	star_vid.video_id = &"vid_star"
	star_vid.tags = [&"shooting_star", &"fireflies", &"night_vibe"]
	star_vid.target_views = 2200
	var star_cms: Array[Dictionary] = cgen.generate_comments(star_vid, rng, 0.85, {})
	var has_star_or_firefly_cm: bool = false
	for cm: Dictionary in star_cms:
		var t_str: String = String(cm.get("tag", ""))
		if t_str == "shooting_star" or t_str == "fireflies":
			has_star_or_firefly_cm = true
			break
	check(has_star_or_firefly_cm, "Comentários do VibeTube reagem às tags shooting_star e fireflies")

	# 3) Pedido de inscrito no publish_video + Marcos & Permutas (100/500/1000/5000)
	var sim := VibeTubeSimulator.new(334455)
	var needs := NeedsSimulator.new()
	var inv := Inventory.new()
	inv.setup_starter_pack()
	var shop := ShopSystem.new()

	var req_d1: Dictionary = sim.trends.get_daily_request(1)
	var req_spots: Array = req_d1.get("required_scenic_ids", []) as Array
	var req_tags: Array = req_d1.get("required_tags", []) as Array
	var match_clip1 := _make_clip(&"mc1", [&"campfire_cooking", &"rain", &"cozy_shelter_rain"], 35.0, false)
	if not req_spots.is_empty():
		match_clip1.scenic_spot_id = req_spots[0] as StringName
	for rt: Variant in req_tags:
		if not match_clip1.tags.has(rt as StringName):
			match_clip1.tags.append(rt as StringName)
	var match_clip2 := _make_clip(&"mc2", [&"lake", &"golden_hour"], 32.0, false)
	match_clip2.scenic_spot_id = &"poco_da_nascente"

	sim.subscribers = 120
	sim.milestones.sync_subscribers(sim.subscribers)
	check(
		sim.milestones.get_state(&"ms_100") == VibeTubeMilestones.STATE_ACTIVE_OFFER,
		"Bater 100 inscritos desbloqueia proposta de permuta ms_100"
	)

	var money_before: int = needs.money
	var mix_before: int = inv.get_count(&"trail_mix")
	var pub1: VideoData = sim.publish_video("Atendendo Pedido!", [match_clip1, match_clip2], 1, true, needs, VibeTubeSimulator.STYLE_ASMR)
	check(pub1 != null and pub1.fulfilled_request, "publish_video detecta e premia Pedido de Inscrito do Dia 1")
	check(sim.milestones.get_state(&"ms_100") == VibeTubeMilestones.STATE_COMPLETED, "Publicar com campfire_cooking completa marco de 100 inscritos")
	check(needs.money >= money_before + 60, "Permuta de 100 inscritos credita $ 60")
	var delivered: Array[StringName] = sim.deliver_pending_rewards(inv, shop)
	check(delivered.has(&"trail_mix") and inv.get_count(&"trail_mix") == mix_before + 2, "Permuta de 100 inscritos entrega 2x trail_mix na mochila")

	# Publicar 2º vídeo no mesmo dia não recompensa o mesmo pedido duas vezes
	var c_dup1 := _make_clip(&"dc1", match_clip1.tags, 25.0, false)
	c_dup1.scenic_spot_id = match_clip1.scenic_spot_id
	var c_dup2 := _make_clip(&"dc2", [&"road_trip"], 20.0, false)
	var pub2: VideoData = sim.publish_video("Segundo do Dia", [c_dup1, c_dup2], 1, true, needs)
	check(pub2 != null and not pub2.fulfilled_request, "Mesmo pedido diário não é pago duas vezes no mesmo dia")

	# Marcos 500 / 1000 / 5000
	sim.subscribers = 5200
	sim.milestones.sync_subscribers(sim.subscribers)
	check(
		sim.milestones.get_state(&"ms_500") == VibeTubeMilestones.STATE_ACTIVE_OFFER
		and sim.milestones.get_state(&"ms_1000") == VibeTubeMilestones.STATE_ACTIVE_OFFER
		and sim.milestones.get_state(&"ms_5000") == VibeTubeMilestones.STATE_ACTIVE_OFFER,
		"Marcos 500, 1.000 e 5.000 ativam ofertas ao atingir inscritos"
	)
	var m_before_high: int = needs.money
	var high_c1 := _make_clip(&"hc1", [&"rain", &"lake"], 40.0, false)
	var high_c2 := _make_clip(&"hc2", [&"golden_hour"], 30.0, false)
	sim.publish_video("Especial 5K", [high_c1, high_c2], 2, true, needs)
	check(
		sim.milestones.get_state(&"ms_500") == VibeTubeMilestones.STATE_COMPLETED
		and sim.milestones.get_state(&"ms_1000") == VibeTubeMilestones.STATE_COMPLETED
		and sim.milestones.get_state(&"ms_5000") == VibeTubeMilestones.STATE_COMPLETED,
		"Marcos 500/1000/5000 completam quando tags batem"
	)
	check(needs.money == m_before_high + 140 + 260 + 550, "Recompensas financeiras dos marcos somadas corretamente")


func _test_thumbnail_cache_lru_and_headless() -> void:
	var temp_dir: String = temp_user_path("test_vt_thumbs", "dir")
	var img := Image.create(640, 360, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.32, 0.54, 0.40, 1.0))

	var keep: Array[String] = []
	for i: int in 45:
		var cid := StringName("lru_clip_%02d" % i)
		var saved: String = ThumbnailCache.save_image_thumbnail(img, cid, keep, temp_dir)
		check(not saved.is_empty(), "Thumbnail %d gravada em disco" % i)
		if i >= 40:
			keep.append(saved)

	var abs_dir: String = ProjectSettings.globalize_path(temp_dir)
	var dir: DirAccess = DirAccess.open(abs_dir)
	var count_files: int = 0
	if dir != null:
		dir.list_dir_begin()
		var fname: String = dir.get_next()
		while not fname.is_empty():
			if not dir.current_is_dir() and fname.ends_with(".jpg"):
				count_files += 1
			fname = dir.get_next()
		dir.list_dir_end()
	check(
		count_files <= ThumbnailCache.MAX_DISK_THUMBNAILS,
		"Limpeza LRU limita miniaturas em disco a <= %d (encontrado=%d)" % [
			ThumbnailCache.MAX_DISK_THUMBNAILS, count_files
		]
	)
	var last_tex: ImageTexture = ThumbnailCache.get_texture(keep[keep.size() - 1])
	check(
		last_tex != null and last_tex.get_width() == 256 and last_tex.get_height() == 144,
		"ImageTexture carregada do cache possui dimensão 256x144"
	)

	# Limpeza da pasta temporária de miniaturas
	ThumbnailCache.clear_memory_cache()
	if dir != null:
		dir.list_dir_begin()
		var fn: String = dir.get_next()
		while not fn.is_empty():
			if not dir.current_is_dir():
				DirAccess.remove_absolute(abs_dir.path_join(fn))
			fn = dir.get_next()
		dir.list_dir_end()
		DirAccess.remove_absolute(abs_dir)


func _test_full_capture_publish_payout_flow() -> void:
	var world: ValleyWorld = VALLEY_WORLD_SCENE.instantiate() as ValleyWorld
	main.add_child(world)

	var player: PlayerController = PLAYER_SCENE.instantiate() as PlayerController
	main.add_child(player)
	player.setup(world.get_surface_mask())

	var camp := CampManager.new()
	main.add_child(camp)
	camp.setup(world, player)

	var lighting := WorldLighting.new()
	lighting.paused = true
	main.add_child(lighting)
	lighting.setup(world.world_environment, world.sun_light)

	var weather := WeatherSystem.new()
	weather.auto_cycle = false
	main.add_child(weather)
	weather.setup(lighting, player, player)

	var ambience := AmbienceDirector.new()
	main.add_child(ambience)
	ambience.setup(world.layout, world.get_surface_mask(), lighting, weather, player)

	var capture := ClipCapture.new()
	capture.simulator.set_seed(90909)
	main.add_child(capture)
	capture.setup(world, player, camp, lighting, weather, ambience)

	var hud: GameHUD = HUD_SCENE.instantiate() as GameHUD
	main.add_child(hud)
	hud.setup(player, weather.forecast)

	var vt_ui: VibeTubeUI = VT_UI_SCENE.instantiate() as VibeTubeUI
	main.add_child(vt_ui)
	vt_ui.setup(capture, player, hud, lighting, null, weather.forecast)

	await wait_physics_frames(3)
	player.activate_camera()

	# 1) Enquadramento real no Poço da Nascente: de frente vs de costas
	lighting.set_time(1, 18.0)
	weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	var lake_pos := Vector3(1.5, world.height_at(1.5, -51.0) + 0.08, -51.0)
	player.teleport_to(lake_pos, deg_to_rad(-76.0))
	vt_ui.open_viewfinder()
	await wait_frames(3)

	var frame_front: Dictionary = capture.inspect_current_frame()
	check(bool(frame_front.get("framing_perfect", false)), "Olhar direto para o Poço da Nascente ativa Enquadramento Perfeito")
	check_near(float(frame_front.get("framing_bonus", 1.0)), 1.25, 0.01, "Enquadramento Perfeito aplica +25% (1.25x)")

	var clip1: ClipData = capture.capture_clip()
	check(clip1.scenic_spot_id == &"poco_da_nascente", "Clipe 1 detecta ponto cênico Poço da Nascente")
	check(clip1.tags.has(&"golden_hour"), "Clipe 1 detecta luz dourada (18:00)")
	check_near(clip1.framing_bonus, 1.25, 0.01, "ClipData guarda framing_bonus = 1.25")
	if is_headless:
		check(clip1.thumbnail_path.is_empty(), "Em headless capture_thumbnail retorna string vazia com segurança")
	else:
		check(
			clip1.thumbnail_path.begins_with("user://thumbnails/") and FileAccess.file_exists(clip1.thumbnail_path),
			"Em modo gráfico salva miniatura real em user://thumbnails/ (%s)" % clip1.thumbnail_path
		)

	# Testa gravação segurada (~2,0 s) no viewfinder com barra REC preenchida
	var clips_before_hold: int = capture.simulator.clips.size()
	Input.action_press(&"jump")
	vt_ui._viewfinder.step(0.95, capture)
	check(vt_ui.get_rec_progress() >= 0.40 and vt_ui.get_rec_progress() < 1.0, "Segurar [Espaço] preenche barra REC gradualmente")
	await take_shot("vibetube_01_viewfinder")
	vt_ui._viewfinder.step(1.25, capture)
	Input.action_release(&"jump")
	check(capture.simulator.clips.size() == clips_before_hold + 1, "Segurar 2,0 s no viewfinder conclui gravação do clipe")
	vt_ui._viewfinder.step(0.05, capture)

	# De costas para o Poço da Nascente (yaw oposto = +104°)
	player.teleport_to(lake_pos, deg_to_rad(104.0))
	await wait_frames(2)
	var frame_back: Dictionary = capture.inspect_current_frame()
	check(
		(frame_back["scenic_id"] as StringName) == &"" and not bool(frame_back.get("framing_perfect", false)),
		"De costas para o ponto cênico não ativa scenic_id nem Enquadramento Perfeito"
	)
	check(
		float(frame_front["points"]) > float(frame_back["points"]),
		"Pontuação enquadrando o alvo (%.0f) > de costas (%.0f)" % [float(frame_front["points"]), float(frame_back["points"])]
	)

	# 2) Acampamento + fogareiro + oclusão WORLD_SOLID + evento raro
	var tent_xz := Vector2(66.0, -14.0)
	var stove_xz := Vector2(66.0, -17.0)
	camp.place_at(&"tent", tent_xz, 0.0)
	camp.place_at(&"camp_stove", stove_xz, 0.0)
	lighting.set_time(1, 23.0)
	weather.set_weather(WeatherSystem.WeatherKind.RAIN, true)
	player.teleport_to(Vector3(66.0, world.height_at(66.0, -15.2) + 0.08, -15.2), 0.0)
	ambience.trigger_rare_event_now(&"owl_call", player.global_position + Vector3(0.0, 0.0, 18.0))
	await wait_physics_frames(2)

	# Teste de oclusão com parede WORLD_SOLID entre câmera e fogareiro
	var blocker := StaticBody3D.new()
	blocker.collision_layer = PhysicsLayers.WORLD_SOLID
	blocker.collision_mask = 0
	var b_col := CollisionShape3D.new()
	var b_shape := BoxShape3D.new()
	b_shape.size = Vector3(4.0, 3.0, 0.4)
	b_col.shape = b_shape
	blocker.add_child(b_col)
	blocker.position = Vector3(66.0, world.height_at(66.0, -16.1) + 1.2, -16.1)
	main.add_child(blocker)
	await wait_physics_frames(2)

	var frame_occluded: Dictionary = capture.inspect_current_frame()
	check(
		not (frame_occluded["tags"] as Array).has(&"campfire_cooking"),
		"Parede WORLD_SOLID bloqueando visão impede foco no fogareiro"
	)
	blocker.queue_free()
	await wait_physics_frames(2)

	player.teleport_to(Vector3(66.0, world.height_at(66.0, -16.0) + 0.08, -16.0), 0.0)
	await wait_frames(2)
	var clip2: ClipData = capture.capture_clip()
	check(clip2.has_rare_night_event, "Clipe 2 captura bônus de evento noturno raro")
	check(clip2.tags.has(&"rain") and clip2.tags.has(&"campfire_cooking"), "Clipe 2 detecta chuva e fogareiro")

	# 3) Tentar publicar na mata sem sinal -> bloqueado; publicar no Wi-Fi -> sucesso + comentários
	var blocked: VideoData = capture.simulator.publish_video(
		"Sem sinal", [clip1, clip2], 1, SignalCoverage.has_signal_at(player.global_position), player.needs
	)
	check(blocked == null, "Publicação bloqueada na floresta sem sinal de internet")

	var wifi_pos := Vector3(ValleyLayout.VILLAGE_CENTER.x, ValleyLayout.VILLAGE_Y + 0.08, ValleyLayout.VILLAGE_CENTER.y)
	player.teleport_to(wifi_pos, 0.0)
	check(SignalCoverage.has_signal_at(player.global_position), "Varanda Wi-Fi oferece sinal para upload")
	var energy_before: float = player.needs.energy
	var published: VideoData = capture.simulator.publish_video(
		"Noite na Mata sob Chuva!", [clip1, clip2], 1, true, player.needs, VibeTubeSimulator.STYLE_ASMR
	)
	check(published != null, "Vídeo publicado com sucesso na área com sinal")
	check(published.comments.size() >= 3 and published.comments.size() <= 5, "Vídeo publicado recebe 3–5 comentários reativos")
	check(player.needs.energy < energy_before, "Editar/publicar vídeo consome energia")

	# 4) Avança 5 dias gerando histórico de 7 dias e Resumo da Manhã
	var money_before: int = player.needs.money
	var total_paid: int = 0
	for d_idx: int in range(2, 7):
		total_paid += capture.simulator.process_daily_payout(player.needs, d_idx)

	check(capture.simulator.total_views > 0, "Views acumuladas após 5 dias (%d)" % capture.simulator.total_views)
	check(capture.simulator.subscribers > 0, "Inscritos ganhos após 5 dias (%d)" % capture.simulator.subscribers)
	check(total_paid > 0 and player.needs.money == money_before + total_paid, "Receita RPM creditada ($ %d)" % total_paid)
	check(capture.simulator.has_unseen_morning_summary(), "Avançar dia marca Resumo da Manhã como não visto")
	check(capture.simulator.get_recent_daily_history(7).size() == 5, "Histórico diário acumula 5 dias para o mini-gráfico")

	# 5) UI: Resumo da Manhã + Estúdio + Foco do LineEdit + Vídeos/Comentários + Marcos/Tendências
	# Grava 2 clipes novos para aparecerem com miniaturas na lista do Estúdio
	player.teleport_to(lake_pos, deg_to_rad(-76.0))
	await wait_frames(2)
	var c_ui1: ClipData = capture.capture_clip()
	var c_ui2: ClipData = capture.capture_clip()
	player.teleport_to(wifi_pos, 0.0)

	hud.set_morning_badge(true)
	vt_ui.open_studio()
	await wait_frames(3)
	check(vt_ui.is_morning_modal_visible(), "Abrir celular com resumo pendente exibe Resumo da Manhã")
	await take_shot("vibetube_05_morning_summary")

	vt_ui._on_morning_modal_dismissed()
	vt_ui._studio_panel_view._selected_clip_ids = [c_ui1.clip_id, c_ui2.clip_id]
	vt_ui._studio_panel_view._select_style(VibeTubeSimulator.STYLE_ASMR)
	vt_ui._refresh_active_tab()
	await wait_frames(3)
	check(not capture.simulator.has_unseen_morning_summary(), "Fechar modal marca Resumo da Manhã como lido")

	# Validação de foco do LineEdit (Tab não fecha celular, Esc só libera foco)
	vt_ui._studio_panel_view._title_edit.grab_focus()
	await wait_frames(1)
	check(vt_ui.is_title_focused(), "LineEdit de título recebe foco corretamente")
	var tab_ev := InputEventAction.new()
	tab_ev.action = &"toggle_phone"
	tab_ev.pressed = true
	vt_ui._input(tab_ev)
	check(vt_ui.is_studio_open(), "Pressionar Tab com foco no LineEdit NÃO fecha o celular")

	var esc_ev := InputEventAction.new()
	esc_ev.action = &"cancel"
	esc_ev.pressed = true
	vt_ui._input(esc_ev)
	check(not vt_ui.is_title_focused() and vt_ui.is_studio_open(), "Pressionar Esc libera foco do LineEdit mantendo celular aberto")

	await take_shot("vibetube_02_studio_ui")

	vt_ui.select_phone_tab(&"videos")
	await wait_frames(3)
	await take_shot("vibetube_03_videos_comments")

	vt_ui.select_phone_tab(&"trends")
	await wait_frames(3)
	await take_shot("vibetube_04_milestones_trends")

	vt_ui.close_all()

	# Limpa miniaturas temporárias gravadas durante o teste gráfico
	for c: ClipData in capture.simulator.clips:
		if not c.thumbnail_path.is_empty() and FileAccess.file_exists(c.thumbnail_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(c.thumbnail_path))
			ThumbnailCache.invalidate_texture(c.thumbnail_path)


func _make_clip(cid: StringName, tags: Array[StringName], pts: float, rare: bool) -> ClipData:
	var c := ClipData.new()
	c.clip_id = cid
	c.label = String(cid)
	c.tags = tags
	c.base_points = pts
	c.has_rare_night_event = rare
	return c
