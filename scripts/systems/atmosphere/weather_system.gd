class_name WeatherSystem
extends Node3D
## Controla os 3 climas do MVP (Limpo, Nublado/Neblina, Chuva), partículas de chuva e impacto no conforto.

enum WeatherKind {
	CLEAR = 0,
	CLOUDY = 1,
	RAIN = 2,
}

var current_weather: WeatherKind = WeatherKind.CLEAR
var rain_intensity: float = 0.0
var auto_cycle: bool = true
var forecast: WeatherForecast = WeatherForecast.new()

var _lighting: WorldLighting = null
var _follow_target: Node3D = null
var _player: PlayerController = null
var _rain_particles: CPUParticles3D = null
var _rng: RandomNumberGenerator = RandomNumberGenerator.new()
var _next_change_timer: float = 240.0
var _last_forecast_day: int = -1
var _last_forecast_block: int = -1


func _ready() -> void:
	_rng.seed = 50505
	_build_rain_particles()


func setup(lighting: WorldLighting, follow_target: Node3D, player: PlayerController = null) -> void:
	_lighting = lighting
	_follow_target = follow_target
	_player = player
	if auto_cycle and _lighting != null and forecast != null:
		sync_to_forecast(true)
	else:
		set_weather(current_weather, true)


func set_forecast_seed(seed_value: int) -> void:
	if forecast == null:
		forecast = WeatherForecast.new(seed_value)
	else:
		forecast.set_seed(seed_value)
	_last_forecast_day = -1
	_last_forecast_block = -1


func sync_to_forecast(instant: bool = false) -> void:
	if not auto_cycle or _lighting == null or forecast == null:
		return
	var eff_day: int = forecast.effective_day_for(_lighting.day_count, _lighting.hour)
	var block: int = WeatherForecast.block_for_hour(_lighting.hour)
	_last_forecast_day = eff_day
	_last_forecast_block = block
	var target: WeatherKind = forecast.weather_for(_lighting.day_count, _lighting.hour)
	if target != current_weather or instant:
		set_weather(target, instant)


func mark_forecast_block_synced() -> void:
	if _lighting == null or forecast == null:
		return
	_last_forecast_day = forecast.effective_day_for(_lighting.day_count, _lighting.hour)
	_last_forecast_block = WeatherForecast.block_for_hour(_lighting.hour)


func set_weather(kind: WeatherKind, instant: bool = false) -> void:
	current_weather = kind
	if instant:
		rain_intensity = 1.0 if kind == WeatherKind.RAIN else 0.0
	_apply_weather_state()
	Events.weather_changed.emit(get_weather_id())


func set_weather_by_id(weather_id: StringName, instant: bool = true) -> void:
	match weather_id:
		&"cloudy":
			set_weather(WeatherKind.CLOUDY, instant)
		&"rain":
			set_weather(WeatherKind.RAIN, instant)
		_:
			set_weather(WeatherKind.CLEAR, instant)


func get_weather_id() -> StringName:
	match current_weather:
		WeatherKind.CLOUDY:
			return &"cloudy"
		WeatherKind.RAIN:
			return &"rain"
		_:
			return &"clear"


func _process(delta: float) -> void:
	if auto_cycle:
		if _lighting != null and forecast != null:
			var eff_day: int = forecast.effective_day_for(_lighting.day_count, _lighting.hour)
			var block: int = WeatherForecast.block_for_hour(_lighting.hour)
			if eff_day != _last_forecast_day or block != _last_forecast_block:
				_last_forecast_day = eff_day
				_last_forecast_block = block
				var target: WeatherKind = forecast.weather_for(_lighting.day_count, _lighting.hour)
				if target != current_weather:
					set_weather(target, false)
		else:
			_next_change_timer -= delta
			if _next_change_timer <= 0.0:
				_next_change_timer = _rng.randf_range(180.0, 360.0)
				var roll: float = _rng.randf()
				if roll < 0.50:
					set_weather(WeatherKind.CLEAR, false)
				elif roll < 0.78:
					set_weather(WeatherKind.CLOUDY, false)
				else:
					set_weather(WeatherKind.RAIN, false)

	var target_rain: float = 1.0 if current_weather == WeatherKind.RAIN else 0.0
	rain_intensity = move_toward(rain_intensity, target_rain, delta * 0.45)

	if _rain_particles != null:
		_rain_particles.emitting = rain_intensity > 0.05
		if _follow_target != null and is_instance_valid(_follow_target):
			_rain_particles.global_position = _follow_target.global_position + Vector3(0.0, 12.0, 0.0)

	if _player != null and is_instance_valid(_player):
		_player.is_raining = rain_intensity > 0.25


func _apply_weather_state() -> void:
	if _rain_particles != null:
		_rain_particles.emitting = current_weather == WeatherKind.RAIN
	if _player != null and is_instance_valid(_player):
		_player.is_raining = current_weather == WeatherKind.RAIN
	if _lighting == null:
		return
	match current_weather:
		WeatherKind.CLEAR:
			_lighting.set_weather_modifiers(1.0, 1.0, Color(1.0, 1.0, 1.0))
		WeatherKind.CLOUDY:
			_lighting.set_weather_modifiers(0.78, 2.3, Color(0.76, 0.80, 0.84))
		WeatherKind.RAIN:
			_lighting.set_weather_modifiers(0.58, 3.0, Color(0.58, 0.65, 0.74))


func _build_rain_particles() -> void:
	var drop_mesh := BoxMesh.new()
	drop_mesh.size = Vector3(0.025, 0.55, 0.025)
	var drop_mat := StandardMaterial3D.new()
	drop_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	drop_mat.albedo_color = Color(0.76, 0.86, 0.96, 0.42)
	drop_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop_mesh.material = drop_mat

	_rain_particles = CPUParticles3D.new()
	_rain_particles.name = "RainParticles"
	_rain_particles.emitting = false
	_rain_particles.amount = 260
	_rain_particles.lifetime = 1.1
	_rain_particles.preprocess = 0.8
	_rain_particles.mesh = drop_mesh
	_rain_particles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain_particles.emission_box_extents = Vector3(16.0, 1.5, 16.0)
	_rain_particles.direction = Vector3(0.08, -1.0, 0.04)
	_rain_particles.spread = 3.0
	_rain_particles.gravity = Vector3(0.0, -6.0, 0.0)
	_rain_particles.initial_velocity_min = 14.0
	_rain_particles.initial_velocity_max = 18.0
	_rain_particles.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rain_particles)
