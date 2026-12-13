class_name WeatherForecast
extends RefCounted
## Previsão do tempo diária determinística em 3 blocos: Manhã (06-12), Tarde (12-18) e Noite (18-06).

const DEFAULT_SEED: int = 202611

const BLOCK_MORNING: int = 0
const BLOCK_AFTERNOON: int = 1
const BLOCK_NIGHT: int = 2

var base_seed: int = DEFAULT_SEED


func _init(seed_value: int = DEFAULT_SEED) -> void:
	set_seed(seed_value)


func set_seed(seed_value: int) -> void:
	base_seed = maxi(1, seed_value)


static func block_for_hour(hour: float) -> int:
	var h: float = fposmod(hour, 24.0)
	if h >= 6.0 and h < 12.0:
		return BLOCK_MORNING
	if h >= 12.0 and h < 18.0:
		return BLOCK_AFTERNOON
	return BLOCK_NIGHT


## Mapeia madrugada (00:00-06:00) para a continuação da noite do dia anterior (exceto Dia 1).
func effective_day_for(day: int, hour: float) -> int:
	var d: int = maxi(1, day)
	var h: float = fposmod(hour, 24.0)
	if h < 6.0 and d > 1:
		return d - 1
	return d


## Retorna o plano determinístico completo de 3 blocos para um dado dia (>= 1).
func get_day_plan(day: int) -> Dictionary:
	var d: int = maxi(1, day)
	var rng := RandomNumberGenerator.new()
	rng.seed = (base_seed * 104729) ^ (d * 2654435761)
	var _warmup: int = rng.randi()

	var morning: WeatherSystem.WeatherKind = (
		WeatherSystem.WeatherKind.CLEAR
		if d == 1
		else _roll_weather(rng.randf(), 0.52, 0.84)
	)
	var afternoon: WeatherSystem.WeatherKind = _roll_weather(rng.randf(), 0.55, 0.80)
	var night: WeatherSystem.WeatherKind = _roll_weather(rng.randf(), 0.48, 0.72)

	var event_id: StringName = CampingSchedule.get_event_for_day(d)
	if event_id == CampingSchedule.STARGAZING_NIGHT:
		night = WeatherSystem.WeatherKind.CLEAR

	return {
		"day": d,
		"morning": morning,
		"afternoon": afternoon,
		"night": night,
		"event_id": event_id,
	}


func weather_for(day: int, hour: float) -> WeatherSystem.WeatherKind:
	var eff_day: int = effective_day_for(day, hour)
	var plan: Dictionary = get_day_plan(eff_day)
	var block: int = block_for_hour(hour)
	match block:
		BLOCK_MORNING:
			return int(plan["morning"]) as WeatherSystem.WeatherKind
		BLOCK_AFTERNOON:
			return int(plan["afternoon"]) as WeatherSystem.WeatherKind
		_:
			return int(plan["night"]) as WeatherSystem.WeatherKind


func has_rain_on_day(day: int) -> bool:
	var plan: Dictionary = get_day_plan(day)
	return (
		int(plan["morning"]) == WeatherSystem.WeatherKind.RAIN
		or int(plan["afternoon"]) == WeatherSystem.WeatherKind.RAIN
		or int(plan["night"]) == WeatherSystem.WeatherKind.RAIN
	)


func is_all_clear_on_day(day: int) -> bool:
	var plan: Dictionary = get_day_plan(day)
	return (
		int(plan["morning"]) == WeatherSystem.WeatherKind.CLEAR
		and int(plan["afternoon"]) == WeatherSystem.WeatherKind.CLEAR
		and int(plan["night"]) == WeatherSystem.WeatherKind.CLEAR
	)


func had_rain_previous_day(day: int) -> bool:
	if day <= 1:
		return false
	return has_rain_on_day(day - 1)


func format_summary(day: int) -> String:
	var plan: Dictionary = get_day_plan(day)
	var m_txt: String = "Manhã %s" % weather_block_label(int(plan["morning"]) as WeatherSystem.WeatherKind)
	var a_txt: String = "Tarde %s" % weather_block_label(int(plan["afternoon"]) as WeatherSystem.WeatherKind)
	var n_kind: WeatherSystem.WeatherKind = int(plan["night"]) as WeatherSystem.WeatherKind
	var n_txt: String = "Chuva após 18h" if n_kind == WeatherSystem.WeatherKind.RAIN else "Noite %s" % weather_block_label(n_kind)
	if CampingSchedule.is_stargazing_night(day) and n_kind == WeatherSystem.WeatherKind.CLEAR:
		n_txt = "Noite Limpa (Estrelas ★)"
	return "%s → %s → %s" % [m_txt, a_txt, n_txt]


func format_tomorrow_alert(day: int) -> String:
	var next_day: int = maxi(1, day) + 1
	if has_rain_on_day(next_day):
		return "Amanhã (Dia %d) promete chuva: %s" % [next_day, format_summary(next_day)]
	if is_all_clear_on_day(next_day):
		return "Amanhã (Dia %d): céu limpo o dia todo!" % next_day
	return "Amanhã (Dia %d): %s" % [next_day, format_summary(next_day)]


func get_next_block_label(day: int, hour: float) -> String:
	var eff_day: int = effective_day_for(day, hour)
	var block: int = block_for_hour(hour)
	match block:
		BLOCK_MORNING:
			var plan_m: Dictionary = get_day_plan(eff_day)
			return "Tarde: %s" % weather_short_name(int(plan_m["afternoon"]) as WeatherSystem.WeatherKind)
		BLOCK_AFTERNOON:
			var plan_a: Dictionary = get_day_plan(eff_day)
			return "Noite: %s" % weather_short_name(int(plan_a["night"]) as WeatherSystem.WeatherKind)
		_:
			var next_plan: Dictionary = get_day_plan(eff_day + 1)
			return "Amanhã: %s" % weather_short_name(int(next_plan["morning"]) as WeatherSystem.WeatherKind)


static func weather_block_label(kind: WeatherSystem.WeatherKind) -> String:
	match kind:
		WeatherSystem.WeatherKind.CLOUDY:
			return "Nublada"
		WeatherSystem.WeatherKind.RAIN:
			return "com Chuva"
		_:
			return "Limpa"


static func weather_short_name(kind: WeatherSystem.WeatherKind) -> String:
	match kind:
		WeatherSystem.WeatherKind.CLOUDY:
			return "Nublado"
		WeatherSystem.WeatherKind.RAIN:
			return "Chuva"
		_:
			return "Limpo"


func _roll_weather(roll: float, clear_cutoff: float, cloudy_cutoff: float) -> WeatherSystem.WeatherKind:
	if roll < clear_cutoff:
		return WeatherSystem.WeatherKind.CLEAR
	if roll < cloudy_cutoff:
		return WeatherSystem.WeatherKind.CLOUDY
	return WeatherSystem.WeatherKind.RAIN
