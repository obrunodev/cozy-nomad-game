class_name WorldLighting
extends Node
## Fonte única de tempo (dia/hora) e iluminação cozy dinâmica com keyframes suaves.
## Nunca reconstrói terreno/chunks ao trocar dia/noite; desliga sombra abaixo do horizonte.

var config: TimeConfig = TimeConfig.create_default()
var day_count: int = 1
var hour: float = 8.0
var paused: bool = false

var _world_env: WorldEnvironment = null
var _sun_light: DirectionalLight3D = null
var _sky_mat: ProceduralSkyMaterial = null

var _weather_dim: float = 1.0
var _weather_fog_mult: float = 1.0
var _weather_fog_tint: Color = Color(1.0, 1.0, 1.0)
var _emit_accum: float = 0.0

var _keyframes: Array[Dictionary] = []


func _ready() -> void:
	_build_keyframes()


func setup(world_env: WorldEnvironment, sun_light: DirectionalLight3D, p_config: TimeConfig = null) -> void:
	_world_env = world_env
	_sun_light = sun_light
	if p_config != null:
		config = p_config
	else:
		config = TimeConfig.create_default()
	if _world_env != null and _world_env.environment != null and _world_env.environment.sky != null:
		_sky_mat = _world_env.environment.sky.sky_material as ProceduralSkyMaterial
	apply_lighting()
	Events.time_changed.emit(day_count, hour)


func set_time(p_day: int, p_hour: float) -> void:
	day_count = maxi(1, p_day)
	hour = fposmod(p_hour, 24.0)
	apply_lighting()
	Events.time_changed.emit(day_count, hour)


func advance_hours(delta_hours: float) -> void:
	if delta_hours <= 0.0 or is_nan(delta_hours) or is_inf(delta_hours):
		return
	hour += delta_hours
	while hour >= 24.0:
		hour -= 24.0
		day_count += 1
	apply_lighting()
	Events.time_changed.emit(day_count, hour)


func set_weather_modifiers(dim: float, fog_mult: float, fog_tint: Color) -> void:
	_weather_dim = clampf(dim, 0.35, 1.0)
	_weather_fog_mult = clampf(fog_mult, 0.5, 5.0)
	_weather_fog_tint = fog_tint
	apply_lighting()


func is_night() -> bool:
	return hour >= config.night_start_hour or hour <= config.night_end_hour


func is_golden_hour() -> bool:
	return (hour >= 5.5 and hour <= 7.5) or (hour >= 17.0 and hour <= 19.2)


func _process(delta: float) -> void:
	if paused:
		return
	var day_sec: float = maxf(GameSettings.day_duration_seconds, 60.0)
	var delta_hours: float = (delta / day_sec) * 24.0
	hour += delta_hours
	if hour >= 24.0:
		hour -= 24.0
		day_count += 1
	apply_lighting()

	_emit_accum += delta
	if _emit_accum >= 0.5:
		_emit_accum = 0.0
		Events.time_changed.emit(day_count, hour)


func apply_lighting() -> void:
	if _keyframes.is_empty():
		_build_keyframes()
	var sample: Dictionary = _sample_keyframes(hour)

	if _sky_mat != null:
		var top_col: Color = (sample["sky_top"] as Color) * _weather_dim
		var hor_col: Color = (sample["sky_horizon"] as Color).lerp(_weather_fog_tint * 0.65, 1.0 - _weather_dim)
		_sky_mat.sky_top_color = top_col
		_sky_mat.sky_horizon_color = hor_col
		_sky_mat.ground_horizon_color = hor_col.darkened(0.15)
		_sky_mat.ground_bottom_color = (sample["ground_bot"] as Color) * _weather_dim

	if _world_env != null and _world_env.environment != null:
		var env: Environment = _world_env.environment
		env.ambient_light_energy = maxf(float(sample["ambient"]) * lerpf(0.75, 1.0, _weather_dim), 0.18)
		env.fog_density = float(sample["fog_density"]) * _weather_fog_mult
		env.fog_light_color = (sample["fog_color"] as Color).lerp(_weather_fog_tint * 0.72, (1.0 - _weather_dim) * 0.7)

	if _sun_light != null:
		var is_sun_up: bool = hour >= 5.75 and hour <= 18.75
		var pitch_deg: float = -15.0
		var yaw_deg: float = 35.0
		var energy: float = float(sample["light_energy"]) * _weather_dim

		if is_sun_up:
			var sun_t: float = clampf((hour - 5.75) / (18.75 - 5.75), 0.0, 1.0)
			pitch_deg = -sin(sun_t * PI) * 68.0 - 4.0
			yaw_deg = lerpf(-75.0, 85.0, sun_t)
		else:
			# Lua suave azulada à noite (sempre acima do horizonte, sem vazar por baixo do terreno)
			var night_h: float = hour - 19.0 if hour >= 19.0 else hour + 5.0
			var moon_t: float = clampf(night_h / 10.5, 0.0, 1.0)
			pitch_deg = -sin(moon_t * PI) * 52.0 - 8.0
			yaw_deg = lerpf(40.0, -40.0, moon_t)

		_sun_light.rotation_degrees = Vector3(pitch_deg, yaw_deg, 0.0)
		_sun_light.light_color = sample["light_color"] as Color
		_sun_light.light_energy = energy
		# Desliga sombra quando o astro cruza a faixa de horizonte (evita luz vazando sob o terreno)
		var above_horizon: bool = pitch_deg <= -7.0 and energy > 0.08
		_sun_light.shadow_enabled = above_horizon


func _build_keyframes() -> void:
	_keyframes = [
		{
			"hour": 0.0,
			"sky_top": Color(0.03, 0.06, 0.14),
			"sky_horizon": Color(0.08, 0.12, 0.22),
			"ground_bot": Color(0.05, 0.07, 0.10),
			"fog_color": Color(0.08, 0.12, 0.20),
			"fog_density": 0.0011,
			"ambient": 0.28,
			"light_color": Color(0.62, 0.76, 0.98),
			"light_energy": 0.34,
		},
		{
			"hour": 5.5,
			"sky_top": Color(0.10, 0.16, 0.32),
			"sky_horizon": Color(0.46, 0.36, 0.38),
			"ground_bot": Color(0.10, 0.12, 0.14),
			"fog_color": Color(0.42, 0.36, 0.38),
			"fog_density": 0.0012,
			"ambient": 0.36,
			"light_color": Color(0.95, 0.68, 0.50),
			"light_energy": 0.45,
		},
		{
			"hour": 6.5,
			"sky_top": Color(0.28, 0.48, 0.78),
			"sky_horizon": Color(0.96, 0.72, 0.50),
			"ground_bot": Color(0.22, 0.24, 0.20),
			"fog_color": Color(0.92, 0.76, 0.62),
			"fog_density": 0.0009,
			"ambient": 0.56,
			"light_color": Color(1.0, 0.80, 0.56),
			"light_energy": 0.92,
		},
		{
			"hour": 12.0,
			"sky_top": Color(0.26, 0.56, 0.90),
			"sky_horizon": Color(0.76, 0.86, 0.94),
			"ground_bot": Color(0.24, 0.30, 0.22),
			"fog_color": Color(0.76, 0.85, 0.92),
			"fog_density": 0.00055,
			"ambient": 0.68,
			"light_color": Color(1.0, 0.96, 0.88),
			"light_energy": 1.30,
		},
		{
			"hour": 18.0,
			"sky_top": Color(0.24, 0.36, 0.64),
			"sky_horizon": Color(0.96, 0.56, 0.30),
			"ground_bot": Color(0.22, 0.19, 0.16),
			"fog_color": Color(0.92, 0.62, 0.42),
			"fog_density": 0.00095,
			"ambient": 0.54,
			"light_color": Color(1.0, 0.64, 0.36),
			"light_energy": 0.98,
		},
		{
			"hour": 20.5,
			"sky_top": Color(0.05, 0.09, 0.20),
			"sky_horizon": Color(0.14, 0.16, 0.28),
			"ground_bot": Color(0.06, 0.08, 0.12),
			"fog_color": Color(0.10, 0.14, 0.24),
			"fog_density": 0.0011,
			"ambient": 0.30,
			"light_color": Color(0.62, 0.76, 0.98),
			"light_energy": 0.32,
		},
		{
			"hour": 24.0,
			"sky_top": Color(0.03, 0.06, 0.14),
			"sky_horizon": Color(0.08, 0.12, 0.22),
			"ground_bot": Color(0.05, 0.07, 0.10),
			"fog_color": Color(0.08, 0.12, 0.20),
			"fog_density": 0.0011,
			"ambient": 0.28,
			"light_color": Color(0.62, 0.76, 0.98),
			"light_energy": 0.34,
		},
	]


func _sample_keyframes(h: float) -> Dictionary:
	var clamped_h: float = fposmod(h, 24.0)
	for i: int in (_keyframes.size() - 1):
		var a: Dictionary = _keyframes[i]
		var b: Dictionary = _keyframes[i + 1]
		var ha: float = float(a["hour"])
		var hb: float = float(b["hour"])
		if clamped_h >= ha and clamped_h <= hb:
			var t: float = clampf((clamped_h - ha) / maxf(hb - ha, 0.001), 0.0, 1.0)
			return {
				"sky_top": (a["sky_top"] as Color).lerp(b["sky_top"] as Color, t),
				"sky_horizon": (a["sky_horizon"] as Color).lerp(b["sky_horizon"] as Color, t),
				"ground_bot": (a["ground_bot"] as Color).lerp(b["ground_bot"] as Color, t),
				"fog_color": (a["fog_color"] as Color).lerp(b["fog_color"] as Color, t),
				"fog_density": lerpf(float(a["fog_density"]), float(b["fog_density"]), t),
				"ambient": lerpf(float(a["ambient"]), float(b["ambient"]), t),
				"light_color": (a["light_color"] as Color).lerp(b["light_color"] as Color, t),
				"light_energy": lerpf(float(a["light_energy"]), float(b["light_energy"]), t),
			}
	return _keyframes[0]
