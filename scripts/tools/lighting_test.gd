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
