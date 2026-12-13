class_name CampingSchedule
extends RefCounted
## Agenda semanal recorrente do Camping Recanto do Pinhal (ciclo de 7 dias, lógica pura).

enum CampEventKind {
	NONE = 0,
	GUITAR_NIGHT = 1,
	CANTINA_MARKET = 2,
	STARGAZING_NIGHT = 3,
}

const CYCLE_DAYS: int = 7

const EVENT_NONE: StringName = &""
const GUITAR_NIGHT: StringName = &"guitar_night"
const CANTINA_MARKET: StringName = &"cantina_market"
const STARGAZING_NIGHT: StringName = &"stargazing_night"

const EVENTS_DATA: Dictionary[StringName, Dictionary] = {
	&"guitar_night": {
		"kind": CampEventKind.GUITAR_NIGHT,
		"week_day": 3,
		"title": "Noite do Violão na Fogueira Coletiva",
		"short_title": "Noite do Violão (19:30)",
		"hours": "19:30–23:00",
		"description": "Roda acolhedora de violão na fogueira coletiva (19:30–23:00).",
		"price_multiplier": 1.0,
	},
	&"cantina_market": {
		"kind": CampEventKind.CANTINA_MARKET,
		"week_day": 5,
		"title": "Feirinha da Cantina",
		"short_title": "Feirinha da Cantina (-20%)",
		"hours": "Dia todo",
		"description": "20% de desconto em mantimentos e destaque em itens especiais na Cantina.",
		"price_multiplier": 0.8,
	},
	&"stargazing_night": {
		"kind": CampEventKind.STARGAZING_NIGHT,
		"week_day": 6,
		"title": "Noite de Estrelas Cadentes",
		"short_title": "Estrelas Cadentes (Noite)",
		"hours": "20:00–04:00",
		"description": "Céu limpo garantido à noite para observar estrelas cadentes no vale.",
		"price_multiplier": 1.0,
	},
}


static func week_day_for(day: int) -> int:
	return ((maxi(1, day) - 1) % CYCLE_DAYS) + 1


static func get_event_for_day(day: int) -> StringName:
	var wd: int = week_day_for(day)
	for event_id: StringName in EVENTS_DATA.keys():
		var entry: Dictionary = EVENTS_DATA[event_id]
		if int(entry.get("week_day", 0)) == wd:
			return event_id
	return EVENT_NONE


static func get_event_kind(day: int) -> CampEventKind:
	var event_id: StringName = get_event_for_day(day)
	if event_id.is_empty() or not EVENTS_DATA.has(event_id):
		return CampEventKind.NONE
	var entry: Dictionary = EVENTS_DATA[event_id]
	return int(entry.get("kind", CampEventKind.NONE)) as CampEventKind


static func get_event_title(event_id: StringName) -> String:
	if event_id.is_empty() or not EVENTS_DATA.has(event_id):
		return "Dia tranquilo no camping"
	var entry: Dictionary = EVENTS_DATA[event_id]
	return String(entry.get("title", ""))


static func get_event_short_title(event_id: StringName) -> String:
	if event_id.is_empty() or not EVENTS_DATA.has(event_id):
		return ""
	var entry: Dictionary = EVENTS_DATA[event_id]
	return String(entry.get("short_title", ""))


static func get_event_description(event_id: StringName) -> String:
	if event_id.is_empty() or not EVENTS_DATA.has(event_id):
		return "Sem eventos programados — dia livre para explorar e gravar pelo vale."
	var entry: Dictionary = EVENTS_DATA[event_id]
	return String(entry.get("description", ""))


static func get_event_hours(event_id: StringName) -> String:
	if event_id.is_empty() or not EVENTS_DATA.has(event_id):
		return ""
	var entry: Dictionary = EVENTS_DATA[event_id]
	return String(entry.get("hours", ""))


static func get_price_multiplier(day: int) -> float:
	var event_id: StringName = get_event_for_day(day)
	if event_id.is_empty() or not EVENTS_DATA.has(event_id):
		return 1.0
	var entry: Dictionary = EVENTS_DATA[event_id]
	return float(entry.get("price_multiplier", 1.0))


static func is_cantina_market_day(day: int) -> bool:
	return get_event_for_day(day) == CANTINA_MARKET


static func is_stargazing_night(day: int) -> bool:
	return get_event_for_day(day) == STARGAZING_NIGHT


## Lista os próximos `num_days` dias a partir de `from_day` com seu evento (ou vazio).
static func get_upcoming_schedule(from_day: int, num_days: int = CYCLE_DAYS) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var start_d: int = maxi(1, from_day)
	var count: int = maxi(1, num_days)
	for offset: int in count:
		var d: int = start_d + offset
		var ev_id: StringName = get_event_for_day(d)
		out.append({
			"day": d,
			"week_day": week_day_for(d),
			"event_id": ev_id,
			"title": get_event_title(ev_id),
			"short_title": get_event_short_title(ev_id),
			"hours": get_event_hours(ev_id),
			"description": get_event_description(ev_id),
		})
	return out


## Retorna texto curto resumindo o evento de hoje ou o próximo evento especial da semana.
static func get_next_event_banner(from_day: int) -> String:
	var start_d: int = maxi(1, from_day)
	var today_ev: StringName = get_event_for_day(start_d)
	if not today_ev.is_empty():
		return "Hoje (Dia %d): %s — %s" % [start_d, get_event_title(today_ev), get_event_description(today_ev)]
	for offset: int in range(1, CYCLE_DAYS + 1):
		var d: int = start_d + offset
		var ev_id: StringName = get_event_for_day(d)
		if not ev_id.is_empty():
			return "Próx. evento (Dia %d): %s (%s)" % [d, get_event_title(ev_id), get_event_hours(ev_id)]
	return ""
