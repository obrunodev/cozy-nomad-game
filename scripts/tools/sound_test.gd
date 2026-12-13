extends TestRunner
## Valida AmbienceScheduler (cooldowns/regras headless), AudioStreamSynchronized, LowPassFilter e pico AudioServer (--sound-test).

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")


func run() -> void:
	_test_ambience_scheduler_rules()
	_test_surface_and_bike_audio_bank()
	await _test_synchronized_layers_and_audio_server()
	finish()


func _test_surface_and_bike_audio_bank() -> void:
	for surf: StringName in [&"wood", &"grass", &"forest", &"gravel"]:
		var step_rand: AudioStreamRandomizer = ProceduralAudioBank.get_footstep_randomizer(surf)
		check(step_rand != null and step_rand.streams_count == 4, "AudioStreamRandomizer de passos '%s' possui 4 variações" % String(surf))
		var tire_wav: AudioStreamWAV = ProceduralAudioBank.get_bike_tire_loop(surf)
		check(tire_wav != null and tire_wav.data.size() > 1000, "Loop procedural de pneu '%s' sintetizado em RAM" % String(surf))
	var bell_wav: AudioStreamWAV = ProceduralAudioBank.get_bike_bell_stream()
	check(bell_wav != null and bell_wav.data.size() > 1000, "Campainha da bicicleta sintetizada em RAM")
	var land_wav: AudioStreamWAV = ProceduralAudioBank.get_hop_land_stream()
	check(land_wav != null and land_wav.data.size() > 500, "Som de aterrissagem sintetizado em RAM")


func _test_ambience_scheduler_rules() -> void:
	# 1) Determinismo com seed fixa
	var s1 := AmbienceScheduler.new(77777)
	var s2 := AmbienceScheduler.new(77777)
	var events_a: Array[StringName] = []
	var events_b: Array[StringName] = []

	var last_trigger_t: float = -1000.0
	var min_gap_observed: float = 99999.0
	var front_cone_violations: int = 0
	var listener_pos := Vector3(10.0, 5.0, 10.0)
	var listener_fwd := Vector3(0.0, 0.0, -1.0)

	for step_i: int in 3600:
		var t_sec: float = float(step_i)
		var r1: AmbienceScheduler.TriggerResult = s1.step(1.0, 23.5, true, false, listener_pos, listener_fwd)
		var r2: AmbienceScheduler.TriggerResult = s2.step(1.0, 23.5, true, false, listener_pos, listener_fwd)
		if r1 != null:
			events_a.append(r1.event_id)
			var gap: float = t_sec - last_trigger_t
			if last_trigger_t >= 0.0:
				min_gap_observed = minf(min_gap_observed, gap)
			last_trigger_t = t_sec
			var dir: Vector3 = (r1.world_position - listener_pos).normalized()
			if dir.dot(listener_fwd) > cos(deg_to_rad(100.0)):
				front_cone_violations += 1
		if r2 != null:
			events_b.append(r2.event_id)

	check(events_a.size() >= 10, "Em 1h noturna na floresta disparam eventos raros (obtido %d)" % events_a.size())
	check(events_a == events_b, "AmbienceScheduler 100%% determinístico com a mesma seed")
	check(
		min_gap_observed >= AmbienceScheduler.GLOBAL_MIN_GAP_SEC - 0.1,
		"Trava global impede eventos simultâneos/rajadas (gap min=%.1f s)" % min_gap_observed
	)
	check(
		front_cone_violations == 0,
		"100%% dos eventos raros ocorrem fora do cone frontal de visão (violações=%d)" % front_cone_violations
	)

	# 2) Zero disparos durante o dia (12:00), fora da floresta ou com motor ligado
	var s_day := AmbienceScheduler.new(12345)
	var day_hits: int = 0
	var engine_hits: int = 0
	var village_hits: int = 0
	for _i: int in 1200:
		if s_day.step(1.0, 12.0, true, false, listener_pos, listener_fwd) != null:
			day_hits += 1
		if s_day.step(1.0, 23.0, true, true, listener_pos, listener_fwd) != null:
			engine_hits += 1
		if s_day.step(1.0, 23.0, false, false, listener_pos, listener_fwd) != null:
			village_hits += 1

	check(day_hits == 0, "Zero eventos noturnos raros ao meio-dia (obtido %d)" % day_hits)
	check(engine_hits == 0, "Zero eventos noturnos raros com motor ligado (obtido %d)" % engine_hits)
	check(village_hits == 0, "Zero eventos noturnos raros fora da floresta (obtido %d)" % village_hits)


func _test_synchronized_layers_and_audio_server() -> void:
	var layout := ValleyLayout.new()
	var mask := SurfaceMask.new()
	var lighting := WorldLighting.new()
	lighting.paused = true
	lighting.hour = 23.0
	main.add_child(lighting)

	var player: PlayerController = PLAYER_SCENE.instantiate() as PlayerController
	player.process_mode = Node.PROCESS_MODE_DISABLED
	main.add_child(player)
	player.global_position = Vector3(12.0, 5.0, 40.0) # perto do rio
	player.activate_camera()

	var listener: AudioListener3D = player.get_node_or_null("CameraPivot/CameraSpring/Camera3D/AudioListener3D") as AudioListener3D
	check(listener != null and listener.is_current(), "AudioListener3D presente e ativo no viewport raiz")

	var weather := WeatherSystem.new()
	weather.auto_cycle = false
	main.add_child(weather)
	weather.setup(lighting, player, player)
	weather.set_weather(WeatherSystem.WeatherKind.RAIN, true)

	var director := AmbienceDirector.new()
	main.add_child(director)
	director.setup(layout, mask, lighting, weather, player)

	check(
		director.sync_stream != null and director.sync_stream.stream_count == 5,
		"AudioStreamSynchronized possui exatamente 5 camadas de ambiente"
	)

	# Testa crossfade aberto vs abrigo (chuva aberta -> chuva na lona/teto + LowPassFilter)
	player.is_sheltered = false
	GameSettings.set_ambience_sheltered(false)
	for _i: int in 25:
		director._update_layers(0.2)
	var open_rain_vol: float = director.sync_stream.get_sync_stream_volume(AmbienceDirector.STREAM_RAIN_OPEN)
	var shelter_rain_vol_off: float = director.sync_stream.get_sync_stream_volume(AmbienceDirector.STREAM_RAIN_SHELTER)
	check(
		open_rain_vol > shelter_rain_vol_off + 10.0,
		"Fora do abrigo: chuva aberta (%.1f dB) domina chuva na lona (%.1f dB)" % [open_rain_vol, shelter_rain_vol_off]
	)

	player.is_sheltered = true
	GameSettings.set_ambience_sheltered(true)
	for _i: int in 25:
		director._update_layers(0.2)
	var shelter_rain_vol_on: float = director.sync_stream.get_sync_stream_volume(AmbienceDirector.STREAM_RAIN_SHELTER)
	check(
		shelter_rain_vol_on > -15.0 and GameSettings.is_ambience_sheltered(),
		"Dentro do abrigo: chuva na lona sobe (%.1f dB) com LowPassFilter ativo" % shelter_rain_vol_on
	)

	# Dispara um evento noturno raro posicional e verifica sinal + estado recente
	var signal_received: Array[StringName] = []
	var cb := func(ev_id: StringName, _pos: Vector3) -> void:
		signal_received.append(ev_id)
	Events.rare_night_event_triggered.connect(cb)
	director.trigger_rare_event_now(&"owl_call", player.global_position + Vector3(0.0, 0.0, 20.0))
	Events.rare_night_event_triggered.disconnect(cb)

	check(signal_received.has(&"owl_call"), "AmbienceDirector emite Events.rare_night_event_triggered")
	check(director.is_rare_event_recent(10.0), "AmbienceDirector marca evento raro recente para captura do VibeTube")

	# Quando rodando com janela/áudio real, valida pico no AudioServer (> -60 dB e <= 0 dB sem clipping)
	if not is_headless:
		await wait_seconds(0.35)
		var master_idx: int = AudioServer.get_bus_index(&"Master")
		var peak_l: float = AudioServer.get_bus_peak_volume_left_db(master_idx, 0)
		var peak_r: float = AudioServer.get_bus_peak_volume_right_db(master_idx, 0)
		var peak: float = maxf(peak_l, peak_r)
		check(
			peak > -60.0 and peak <= 0.5,
			"Pico real no AudioServer audível e sem clipping (obtido %.2f dB)" % peak
		)

	GameSettings.set_ambience_sheltered(false)
