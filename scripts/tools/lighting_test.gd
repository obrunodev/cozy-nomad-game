extends TestRunner
## Valida ciclo dia/noite configurável, 3 climas e captura fotos de 06:30, 12:00, 18:00 e 23:00 (--lighting-test).

const VALLEY_WORLD_SCENE: PackedScene = preload("res://scenes/world/valley_world.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BICYCLE_SCENE: PackedScene = preload("res://scenes/vehicles/bicycle.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/game_hud.tscn")

var _world: ValleyWorld = null
var _player: PlayerController = null
var _bike: BicycleController = null
var _camp: CampManager = null
var _lighting: WorldLighting = null
var _weather: WeatherSystem = null
var _juice: AtmosphereJuice = null
var _hud: GameHUD = null


func run() -> void:
	_world = VALLEY_WORLD_SCENE.instantiate() as ValleyWorld
	main.add_child(_world)

	_player = PLAYER_SCENE.instantiate() as PlayerController
	main.add_child(_player)
	_player.setup(_world.get_surface_mask())

	_bike = BICYCLE_SCENE.instantiate() as BicycleController
	main.add_child(_bike)

	_camp = CampManager.new()
	main.add_child(_camp)
	_camp.setup(_world, _player)

	_lighting = WorldLighting.new()
	_lighting.paused = true
	main.add_child(_lighting)
	_lighting.setup(_world.world_environment, _world.sun_light)

	_weather = WeatherSystem.new()
	_weather.auto_cycle = false
	main.add_child(_weather)
	_weather.setup(_lighting, _player, _player)

	if _world.wildlife != null:
		_world.wildlife.bind_player(_player)

	_juice = AtmosphereJuice.new()
	main.add_child(_juice)
	_juice.setup(_world, _player, _camp, _lighting, _weather)

	_hud = HUD_SCENE.instantiate() as GameHUD
	main.add_child(_hud)
	_hud.setup(_player)

	await wait_physics_frames(3)
	_player.activate_camera()

	# Monta acampamento no Lote 01 (deck de madeira no Bosque dos Pinheiros)
	var lot1: Dictionary = _world.layout.camp_lots[0]
	var lot_pos: Vector2 = lot1["pos"]
	var lot_yaw: float = float(lot1["yaw"])
	var b := Basis(Vector3.UP, lot_yaw)

	var tent_off: Vector3 = b * Vector3(0.0, 0.0, 0.55)
	var stove_off: Vector3 = b * Vector3(0.0, 0.0, -1.75)
	var bike_off: Vector3 = b * Vector3(-3.6, 0.0, 0.8)

	var tent_xz := Vector2(lot_pos.x + tent_off.x, lot_pos.y + tent_off.z)
	var stove_xz := Vector2(lot_pos.x + stove_off.x, lot_pos.y + stove_off.z)
	var bike_xz := Vector2(lot_pos.x + bike_off.x, lot_pos.y + bike_off.z)

	check(_camp.place_at(&"tent", tent_xz, lot_yaw), "Barraca montada para teste de iluminação")
	check(_camp.place_at(&"camp_stove", stove_xz, lot_yaw), "Fogareiro aceso para teste de iluminação")

	_bike.global_position = Vector3(bike_xz.x, _world.height_at(bike_xz.x, bike_xz.y) + 0.05, bike_xz.y)
	_bike.global_rotation = Vector3(0.0, lot_yaw + 0.4, 0.0)
	_bike.reset_physics_interpolation()

	var cam_off: Vector3 = b * Vector3(1.6, 0.0, -6.2)
	var view_xz := Vector2(lot_pos.x + cam_off.x, lot_pos.y + cam_off.z)
	var view_pos := Vector3(view_xz.x, _world.height_at(view_xz.x, view_xz.y) + 0.08, view_xz.y)
	var look_dir := (lot_pos - view_xz).normalized()
	_player.teleport_to(view_pos, atan2(-look_dir.x, -look_dir.y))
	_player.set_view_mode(true)
	await wait_frames(3)

	# 1) 06:30 — Amanhecer + Neblina suave
	_lighting.set_time(1, 6.5)
	_weather.set_weather(WeatherSystem.WeatherKind.CLOUDY, true)
	await wait_frames(3)
	check(not _lighting.is_night(), "06:30 não é classificado como noite")
	check(_world.world_environment.environment.ambient_light_energy > 0.3, "Amanhecer tem luz ambiente legível")
	await take_shot("lighting_01_0630_dawn")

	# 2) 12:00 — Meio-dia limpo + Fauna Ambiental (borboletas, pássaros e peixes)
	_lighting.set_time(1, 12.0)
	_weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	await wait_frames(4)
	check(_world.sun_light.shadow_enabled, "Meio-dia mantém sombra solar ativa")
	check(_world.sun_light.light_energy >= 1.0, "Meio-dia tem energia solar cheia")
	check(
		_world.wildlife != null and _world.wildlife.get_active_butterfly_count() >= 12,
		"Fauna diurna mantém 12+ borboletas ativas em dia limpo"
	)
	var fish_pos_list: Array[Vector3] = _world.wildlife.get_fish_positions()
	check(fish_pos_list.size() >= 8, "Poço e Riacho possuem >= 8 peixes ativos (%d)" % fish_pos_list.size())
	var all_fish_in_water: bool = true
	for fp: Vector3 in fish_pos_list:
		if _world.layout.water_distance(fp.x, fp.z) >= -1.2:
			all_fish_in_water = false
			break
	check(all_fish_in_water, "Todos os peixes permanecem estritamente em water_distance < -1.2")

	var bird_list: Array[Vector3] = _world.wildlife.get_bird_positions()
	if not bird_list.is_empty():
		var b_pos: Vector3 = bird_list[0]
		_world.wildlife.step_wildlife(0.05, b_pos + Vector3(3.0, 0.0, 0.0))
		check(_world.wildlife.get_fleeing_bird_count() >= 1, "Pássaro de trilha levanta voo quando jogador chega a < 8 m")
	await take_shot("lighting_02_1200_noon")

	# Foto extra de fauna diurna no Poço da Nascente (peixes e borboletas na margem)
	var lake_cam := Vector3(8.5, _world.height_at(8.5, -52.0) + 1.2, -52.0)
	var lake_dir := (Vector3(ValleyLayout.LAKE_CENTER.x, ValleyLayout.WATER_Y, ValleyLayout.LAKE_CENTER.y) - lake_cam).normalized()
	_player.teleport_to(lake_cam, atan2(-lake_dir.x, -lake_dir.z))
	_player.set_view_mode(false, true)
	await wait_frames(4)
	await take_shot("lighting_05_1200_wildlife")
	_player.teleport_to(view_pos, atan2(-look_dir.x, -look_dir.y))
	_player.set_view_mode(true, true)
	await wait_frames(2)

	# 3) 18:00 — Entardecer dourado
	_lighting.set_time(1, 18.0)
	_weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	await wait_frames(3)
	check(_lighting.is_golden_hour(), "18:00 reconhecido como golden hour")
	await take_shot("lighting_03_1800_sunset")

	# 4) 18:45 — Transição no horizonte (sombra desligada para não vazar sob o terreno)
	_lighting.set_time(1, 18.75)
	await wait_frames(1)
	check(not _world.sun_light.shadow_enabled, "Sombra solar desliga exatamente no horizonte (18:45)")

	# 4b) 05:30 — Madrugada fria ativa vapor de respiração
	_lighting.set_time(1, 5.5)
	await wait_frames(2)
	check(_juice.is_breath_vapor_active(), "Vapor de respiração ativo na madrugada fria (04:00-07:00)")

	# 5) 23:00 — Noite azulada com chuva, fogueira e lanterna da barraca acesas
	_lighting.set_time(1, 23.0)
	_weather.set_weather(WeatherSystem.WeatherKind.RAIN, true)
	await wait_frames(8)
	check(_lighting.is_night(), "23:00 classificado como noite")
	check(_player.is_raining, "WeatherSystem sinaliza is_raining = true durante chuva")
	check(not _juice.is_fireflies_active(), "Vagalumes recolhem-se durante a chuva")
	check(not _world.wildlife.butterflies_mmi.visible, "Borboletas recolhem-se à noite e na chuva")
	check(
		_world.world_environment.environment.ambient_light_energy >= 0.18,
		"Noite mantém luz ambiente azulada mínima legível (nunca 0.0 absoluta)"
	)
	await take_shot("lighting_04_2300_night_rain")

	# 6) Dia 6 (Noite de Estrelas Cadentes) 23:00 limpo — Vagalumes, Estrelas, Estrela Cadente, Fagulhas & Eventos Raros
	_lighting.set_time(6, 23.0)
	_weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	_player.teleport_to(Vector3(4.5, _world.height_at(4.5, -50.5) + 0.1, -50.5), deg_to_rad(-145.0))
	_player.set_view_mode(false, true)
	_player.camera_rig.pitch = 0.16
	_player.camera_rig.apply_angles(_player.current_state, false)
	await wait_frames(4)

	check(_juice.is_fireflies_active(), "Vagalumes ativos à noite sem chuva (19:30-04:30)")
	check(_juice.stars_mmi.visible, "Céu estrelado visível à noite limpa")
	check(_juice.is_stargazing_night_active(), "Dia 6 reconhecido como Noite de Estrelas Cadentes")
	check(
		_juice.get_shooting_star_cooldown_range().y <= 60.0,
		"Estrela cadente 3x mais frequente na Noite de Estrelas Cadentes"
	)
	check(
		_count_omni_lights(_juice) == 0 and _count_omni_lights(_world.wildlife) == 0,
		"Zero OmniLight3D em vagalumes, fagulhas ou fauna ambiental"
	)
	check(
		AtmosphereJuice.FIREFLY_COUNT <= 60
		and AtmosphereJuice.FIREPIT_SPARK_COUNT + 10 <= 36
		and AtmosphereJuice.SPLASH_PARTICLE_COUNT <= 24,
		"Limites seguros de partículas respeitados (vagalumes<=60, fagulhas<=36, splashes<=24)"
	)

	_juice.trigger_shooting_star_now(_player.global_position, _player.get_aim_forward())
	_juice.step_juice(0.35)
	check(_juice.is_shooting_star_recent(10.0), "Estrela cadente marca janela recente de 10 s para o VibeTube")
	check(_juice.shooting_star_mesh.visible, "Estrela cadente visível no céu noturno")

	var clip_cap := ClipCapture.new()
	main.add_child(clip_cap)
	clip_cap.setup(_world, _player, _camp, _lighting, _weather, null, _juice)
	var frame_info: Dictionary = clip_cap.inspect_current_frame()
	var frame_tags: Array = frame_info["tags"] as Array
	check(frame_tags.has(&"fireflies"), "ClipCapture detecta tag 'fireflies' enquadrando vagalumes (%s)" % str(frame_tags))
	check(frame_tags.has(&"shooting_star"), "ClipCapture detecta tag lendária 'shooting_star' (%s)" % str(frame_tags))

	# Feedback visual sutil de eventos noturnos raros (zero terror)
	Events.rare_night_event_triggered.emit(&"owl_call", _player.global_position + Vector3(0.0, 0.0, 18.0))
	await wait_frames(2)
	check(_juice.owl_silhouette.visible, "owl_call exibe silhueta de coruja acima das copas")

	Events.rare_night_event_triggered.emit(&"branch_snap", _player.global_position + _player.get_aim_forward() * 20.0)
	await wait_frames(2)
	check(_juice.rare_eyes_node.visible, "branch_snap exibe olhinhos âmbar breves na mata")
	_player.toggle_flashlight()
	_juice.step_juice(0.05)
	check(not _juice.rare_eyes_node.visible, "Olhinhos âmbar somem silenciosamente ao apontar lanterna")
	_player.toggle_flashlight()

	_juice.trigger_shooting_star_now(_player.global_position, _player.get_aim_forward())
	_juice.step_juice(0.55)
	await take_shot("lighting_06_2300_night_magic")

	finish()


func _count_omni_lights(root: Node) -> int:
	if root == null:
		return 0
	var count: int = 1 if root is OmniLight3D else 0
	for ch: Node in root.get_children():
		count += _count_omni_lights(ch)
	return count
