extends TestRunner
## Valida VibeTubeSimulator (100 simulações determinísticas com seed), captura de clipes e UI (--vibetube-test).

const VALLEY_WORLD_SCENE: PackedScene = preload("res://scenes/world/valley_world.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/game_hud.tscn")
const VT_UI_SCENE: PackedScene = preload("res://scenes/ui/vibetube_ui.tscn")


func run() -> void:
	_test_100_probabilistic_simulations()
	await _test_full_capture_publish_payout_flow()
	finish()


func _test_100_probabilistic_simulations() -> void:
	# 1) Determinismo com seed fixa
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

	# Verifica que existe caso realista onde vídeo com mais views gera menos inscritos que outro mais nichado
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
	hud.setup(player)

	var vt_ui: VibeTubeUI = VT_UI_SCENE.instantiate() as VibeTubeUI
	main.add_child(vt_ui)
	vt_ui.setup(capture, player, hud, lighting)

	await wait_physics_frames(3)
	player.activate_camera()

	# Clipe 1: Poço da Nascente ao pôr do sol (foto do viewfinder!)
	lighting.set_time(1, 18.0)
	weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	var lake_pos := Vector3(1.5, world.height_at(1.5, -51.0) + 0.08, -51.0)
	player.teleport_to(lake_pos, deg_to_rad(-76.0))
	vt_ui.open_viewfinder()
	await wait_frames(3)
	var clip1: ClipData = capture.capture_clip()
	check(clip1.scenic_spot_id == &"poco_da_nascente", "Clipe 1 detecta ponto cênico Poço da Nascente")
	check(clip1.tags.has(&"golden_hour"), "Clipe 1 detecta luz dourada (18:00)")
	await take_shot("vibetube_01_viewfinder")

	# Clipe 2: Acampamento montado na Clareira da Mata Funda (sem sinal!) + fogueira + chuva noturna + evento raro!
	var tent_xz := Vector2(66.0, -14.0)
	var stove_xz := Vector2(66.0, -17.0)
	camp.place_at(&"tent", tent_xz, 0.0)
	camp.place_at(&"camp_stove", stove_xz, 0.0)
	lighting.set_time(1, 23.0)
	weather.set_weather(WeatherSystem.WeatherKind.RAIN, true)
	player.teleport_to(Vector3(66.0, world.height_at(66.0, -16.0) + 0.08, -16.0), 0.0)
	ambience.trigger_rare_event_now(&"owl_call", player.global_position + Vector3(0.0, 0.0, 18.0))
	await wait_frames(2)

	var clip2: ClipData = capture.capture_clip()
	check(clip2.has_rare_night_event, "Clipe 2 captura bônus de evento noturno raro")
	check(clip2.tags.has(&"rain") and clip2.tags.has(&"campfire_cooking"), "Clipe 2 detecta chuva e fogareiro")

	# Tentar publicar na mata sem sinal -> bloqueado
	var blocked: VideoData = capture.simulator.publish_video(
		"Sem sinal", [clip1, clip2], 1, SignalCoverage.has_signal_at(player.global_position), player.needs
	)
	check(blocked == null, "Publicação bloqueada na floresta sem sinal de internet")

	# Ir até a Varanda Wi-Fi da Recepção -> publicar com sinal
	var wifi_pos := Vector3(ValleyLayout.VILLAGE_CENTER.x, ValleyLayout.VILLAGE_Y + 0.08, ValleyLayout.VILLAGE_CENTER.y)
	player.teleport_to(wifi_pos, 0.0)
	check(SignalCoverage.has_signal_at(player.global_position), "Varanda Wi-Fi oferece sinal para upload")
	var energy_before: float = player.needs.energy
	var published: VideoData = capture.simulator.publish_video(
		"Noite na Mata sob Chuva!", [clip1, clip2], 1, true, player.needs
	)
	check(published != null, "Vídeo publicado com sucesso na área com sinal")
	check(player.needs.energy < energy_before, "Editar/publicar vídeo consome energia")

	# Avança 5 dias dormindo e valida recebimento gradual de views, inscritos e dinheiro
	var money_before: int = player.needs.money
	var total_paid: int = 0
	for _d: int in 5:
		total_paid += capture.simulator.process_daily_payout(player.needs)

	check(capture.simulator.total_views > 0, "Views acumuladas após 5 dias (%d)" % capture.simulator.total_views)
	check(capture.simulator.subscribers > 0, "Inscritos ganhos após 5 dias (%d)" % capture.simulator.subscribers)
	check(total_paid > 0 and player.needs.money == money_before + total_paid, "Receita RPM creditada ($ %d)" % total_paid)

	# Foto 2: Interface do VibeTube Studio com canal atualizado
	vt_ui.open_studio()
	await wait_frames(3)
	await take_shot("vibetube_02_studio_ui")


func _make_clip(cid: StringName, tags: Array[StringName], pts: float, rare: bool) -> ClipData:
	var c := ClipData.new()
	c.clip_id = cid
	c.label = String(cid)
	c.tags = tags
	c.base_points = pts
	c.has_rare_night_event = rare
	return c
