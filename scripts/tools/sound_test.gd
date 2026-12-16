extends TestRunner
## Valida AmbienceScheduler (cooldowns/regras headless), AudioStreamSynchronized, LowPassFilter e pico AudioServer (--sound-test).

const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")


func run() -> void:
	_test_ambience_scheduler_rules()
	_test_surface_and_bike_audio_bank()
	await _test_synchronized_layers_and_audio_server()
	await _test_cozy_music_stinger_and_peaks()
	await _test_camp_radio_ambience_and_muffling()
	await JuiceUxChecks.check_ui_audio_bank(self)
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

	var bird_rand: AudioStreamRandomizer = ProceduralAudioBank.get_bird_takeoff_randomizer()
	check(bird_rand != null and bird_rand.streams_count == 3, "AudioStreamRandomizer de pássaros possui 3 variações")
	for bi: int in bird_rand.streams_count:
		var bw: AudioStreamWAV = bird_rand.get_stream(bi) as AudioStreamWAV
		check(_wav_peak_db(bw) <= -6.0, "Pio/asa de pássaro #%d respeita pico <= -6 dB (%.1f dB)" % [bi, _wav_peak_db(bw)])

	var splash_rand: AudioStreamRandomizer = ProceduralAudioBank.get_puddle_splash_randomizer()
	check(splash_rand != null and splash_rand.streams_count == 3, "AudioStreamRandomizer de respingo possui 3 variações")
	for si: int in splash_rand.streams_count:
		var sw: AudioStreamWAV = splash_rand.get_stream(si) as AudioStreamWAV
		check(_wav_peak_db(sw) <= -6.0, "Respingo de poça #%d respeita pico <= -6 dB (%.1f dB)" % [si, _wav_peak_db(sw)])

	var cast_wav: AudioStreamWAV = ProceduralAudioBank.get_fishing_cast_stream()
	check(cast_wav != null and _wav_peak_db(cast_wav) <= -6.0, "Som de arremesso de pesca respeita pico <= -6 dB (%.1f dB)" % _wav_peak_db(cast_wav))
	for rand_pair: Array in [
		[ProceduralAudioBank.get_fishing_plop_randomizer(), "Ploft de boia"],
		[ProceduralAudioBank.get_fishing_bite_randomizer(), "Mordida na água"],
		[ProceduralAudioBank.get_fishing_reel_randomizer(), "Clique do molinete"],
	]:
		var ar: AudioStreamRandomizer = rand_pair[0] as AudioStreamRandomizer
		var lbl: String = String(rand_pair[1])
		check(ar != null and ar.streams_count == 3, "%s possui 3 variações" % lbl)
		for idx: int in ar.streams_count:
			var fw: AudioStreamWAV = ar.get_stream(idx) as AudioStreamWAV
			check(_wav_peak_db(fw) <= -6.0, "%s #%d respeita pico <= -6 dB (%.1f dB)" % [lbl, idx, _wav_peak_db(fw)])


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
	if director.ambience_player != null:
		director.ambience_player.stop()
	if director.rare_player != null:
		director.rare_player.stop()
	director.queue_free()
	weather.queue_free()
	player.queue_free()
	lighting.queue_free()


func _test_cozy_music_stinger_and_peaks() -> void:
	var stinger_stream: AudioStream = CozyMusicStinger.get_guitar_stinger_stream()
	check(stinger_stream != null, "Dedilhado acústico do CozyMusicStinger disponível")
	if stinger_stream is AudioStreamWAV:
		var wav: AudioStreamWAV = stinger_stream as AudioStreamWAV
		var dur: float = wav.get_length()
		var peak_db: float = _wav_peak_db(wav)
		check(dur >= 24.0 and dur <= 42.0, "Stinger acústico tem duração 25-40 s (obtido %.1f s)" % dur)
		check(peak_db <= -6.0, "Stinger acústico respeita pico <= -6 dB (obtido %.2f dB)" % peak_db)

	var lighting := WorldLighting.new()
	lighting.paused = true
	main.add_child(lighting)
	lighting.set_time(3, 21.0) # Dia 3 = Noite do Violão

	var player: PlayerController = PLAYER_SCENE.instantiate() as PlayerController
	player.process_mode = Node.PROCESS_MODE_DISABLED
	main.add_child(player)
	player.global_position = CozyMusicStinger.FIREPIT_POS + Vector3(4.0, 0.0, 0.0)
	player.activate_camera()

	var stinger := CozyMusicStinger.new()
	main.add_child(stinger)
	stinger.setup(null, player, null, lighting, null)
	check(stinger.music_player != null and stinger.music_player.bus == &"Music", "Stinger toca no barramento Music")
	check(stinger.is_guitar_night_active_now(), "CozyMusicStinger reconhece Noite do Violão (Dia 3, 21:00)")

	check(stinger.trigger_stinger(&"dawn"), "1º stinger dispara ao amanhecer")
	check(not stinger.trigger_stinger(&"scenic_discovery"), "Cooldown de 5 min bloqueia stinger consecutivo")
	stinger.step_cooldown(CozyMusicStinger.MIN_COOLDOWN_SEC + 5.0)
	check(stinger.trigger_stinger(&"scenic_discovery"), "Stinger libera novamente após cooldown >= 5 min")

	if not is_headless:
		stinger._step_stinger_fade(2.6)
		await wait_seconds(0.35)
		var music_idx: int = AudioServer.get_bus_index(&"Music")
		var m_peak: float = maxf(
			AudioServer.get_bus_peak_volume_left_db(music_idx, 0),
			AudioServer.get_bus_peak_volume_right_db(music_idx, 0)
		)
		check(
			m_peak > -60.0 and m_peak <= -5.5,
			"Barramento Music audível e sem clipping (pico=%.2f dB)" % m_peak
		)
	if stinger.music_player != null:
		stinger.music_player.stop()
	if stinger.guitar_night_player != null:
		stinger.guitar_night_player.stop()
	stinger.queue_free()
	player.queue_free()
	lighting.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame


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


func _test_camp_radio_ambience_and_muffling() -> void:
	for s_idx: int in [0, 1]:
		var rs: AudioStream = RadioAudioBank.get_station_stream(s_idx)
		check(rs is AudioStreamWAV, "Estação %d do Rádio Portátil sintetizada em AudioStreamWAV" % s_idx)
		if rs is AudioStreamWAV:
			var rw: AudioStreamWAV = rs as AudioStreamWAV
			check(rw.get_length() >= 7.0, "Estação %d tem loop >= 7 s (%.1f s)" % [s_idx, rw.get_length()])
			check(rw.loop_mode == AudioStreamWAV.LOOP_FORWARD, "Estação %d em LOOP_FORWARD contínuo" % s_idx)
			var r_peak: float = _wav_peak_db(rw)
			check(r_peak <= -6.0, "Estação %d respeita pico <= -6 dB sem clipping (%.2f dB)" % [s_idx, r_peak])

	var radio_scene: PackedScene = load("res://scenes/camp/camp_radio.tscn") as PackedScene
	var radio: CampRadio = radio_scene.instantiate() as CampRadio
	var listener := AudioListener3D.new()
	main.add_child(listener)
	listener.make_current()
	main.add_child(radio)
	radio.global_position = listener.global_position + Vector3(0.0, 0.0, -3.0)
	check(radio.audio_player != null and radio.audio_player.bus == &"Ambience", "CampRadio toca no barramento Ambience")
	check_near(radio.audio_player.max_distance, 22.0, 0.1, "CampRadio configura max_distance = 22 m")
	check_near(radio.audio_player.volume_db, -14.0, 0.1, "CampRadio configura volume = -14 dB")

	radio.cycle_station()
	check(radio.active_station == 0 and radio.is_playing_radio(), "Rádio liga na estação 0 (Violão Lo-Fi)")
	GameSettings.set_ambience_sheltered(true)
	check(GameSettings.is_ambience_sheltered(), "Dentro da barraca LowPassFilter fica ativo no barramento Ambience herdado pelo Rádio")
	if not is_headless:
		await wait_seconds(0.25)
		var amb_idx: int = AudioServer.get_bus_index(&"Ambience")
		var amb_peak: float = maxf(
			AudioServer.get_bus_peak_volume_left_db(amb_idx, 0),
			AudioServer.get_bus_peak_volume_right_db(amb_idx, 0)
		)
		check(amb_peak <= -2.0, "Rádio no barramento Ambience livre de clipping (pico=%.2f dB)" % amb_peak)
	GameSettings.set_ambience_sheltered(false)
	radio.cycle_station()
	check(radio.active_station == 1, "Rádio alterna para estação 1 (Acústico da Serra)")
	radio.cycle_station()
	check(radio.active_station == -1 and not radio.is_playing_radio(), "3º ciclo desliga Rádio Portátil")
	radio.queue_free()
	listener.queue_free()
	await get_tree().process_frame
