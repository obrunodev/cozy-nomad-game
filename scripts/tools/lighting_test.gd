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

	_hud = HUD_SCENE.instantiate() as GameHUD
	main.add_child(_hud)
	_hud.setup(_player)

	await wait_physics_frames(3)
	_player.activate_camera()

	# Monta acampamento na Clareira dos Pinheiros (barraca acesa + fogueira acesa + bike)
	var tent_xz := Vector2(-304.0, 297.0)
	var stove_xz := Vector2(-304.0, 293.0)
	check(_camp.place_at(&"tent", tent_xz, 0.0), "Barraca montada para teste de iluminação")
	check(_camp.place_at(&"camp_stove", stove_xz, 0.0), "Fogareiro aceso para teste de iluminação")

	_bike.global_position = Vector3(-307.6, _world.height_at(-307.6, 295.5) + 0.05, 295.5)
	_bike.global_rotation = Vector3(0.0, 0.5, 0.0)
	_bike.reset_physics_interpolation()

	var view_pos := Vector3(-300.5, _world.height_at(-300.5, 288.2) + 0.08, 288.2)
	var look_dir := (Vector2(-304.3, 295.2) - Vector2(view_pos.x, view_pos.z)).normalized()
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

	# 2) 12:00 — Meio-dia limpo
	_lighting.set_time(1, 12.0)
	_weather.set_weather(WeatherSystem.WeatherKind.CLEAR, true)
	await wait_frames(3)
	check(_world.sun_light.shadow_enabled, "Meio-dia mantém sombra solar ativa")
	check(_world.sun_light.light_energy >= 1.0, "Meio-dia tem energia solar cheia")
	await take_shot("lighting_02_1200_noon")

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

	# 5) 23:00 — Noite azulada com chuva, fogueira e lanterna da barraca acesas
	_lighting.set_time(1, 23.0)
	_weather.set_weather(WeatherSystem.WeatherKind.RAIN, true)
	await wait_frames(8)
	check(_lighting.is_night(), "23:00 classificado como noite")
	check(_player.is_raining, "WeatherSystem sinaliza is_raining = true durante chuva")
	check(
		_world.world_environment.environment.ambient_light_energy >= 0.18,
		"Noite mantém luz ambiente azulada mínima legível (nunca 0.0 absoluta)"
	)
	await take_shot("lighting_04_2300_night_rain")

	finish()
