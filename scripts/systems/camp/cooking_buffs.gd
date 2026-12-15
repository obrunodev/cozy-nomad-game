class_name CookingBuffs
extends RefCounted
## Gerencia buffs leves e acolhedores de culinária (lógica pura testável headless).

const BUFF_WELL_FED: StringName = &"well_fed"
const BUFF_MORNING_COFFEE: StringName = &"morning_coffee"

const WELL_FED_DURATION_HOURS: float = 3.0
const MORNING_COFFEE_DURATION_HOURS: float = 2.0
const WELL_FED_ENERGY_DRAIN_MULT: float = 0.80
const COFFEE_SPEED_MULT: float = 1.12

var active_buffs: Dictionary[StringName, float] = {}


func clear() -> void:
	active_buffs.clear()


func apply_buff(buff_id: StringName, duration_hours: float) -> void:
	if buff_id.is_empty() or duration_hours <= 0.0 or is_nan(duration_hours) or is_inf(duration_hours):
		return
	var current: float = float(active_buffs.get(buff_id, 0.0))
	active_buffs[buff_id] = maxf(current, clampf(duration_hours, 0.05, 12.0))


func step(delta_game_hours: float) -> void:
	if delta_game_hours <= 0.0 or is_nan(delta_game_hours) or is_inf(delta_game_hours):
		return
	var expired: Array[StringName] = []
	for key: StringName in active_buffs.keys():
		var rem: float = float(active_buffs[key]) - delta_game_hours
		if rem <= 0.0001:
			expired.append(key)
		else:
			active_buffs[key] = rem
	for key: StringName in expired:
		active_buffs.erase(key)


func has_buff(buff_id: StringName) -> bool:
	return float(active_buffs.get(buff_id, 0.0)) > 0.0


func get_remaining_hours(buff_id: StringName) -> float:
	return maxf(0.0, float(active_buffs.get(buff_id, 0.0)))


func energy_drain_mult() -> float:
	return WELL_FED_ENERGY_DRAIN_MULT if has_buff(BUFF_WELL_FED) else 1.0


func speed_mult() -> float:
	return COFFEE_SPEED_MULT if has_buff(BUFF_MORNING_COFFEE) else 1.0


func get_active_labels() -> Array[String]:
	var out: Array[String] = []
	if has_buff(BUFF_WELL_FED):
		out.append("★ Bem Alimentado (%.1fh)" % get_remaining_hours(BUFF_WELL_FED))
	if has_buff(BUFF_MORNING_COFFEE):
		out.append("☕ Café Coado (%.1fh)" % get_remaining_hours(BUFF_MORNING_COFFEE))
	return out


func to_dict() -> Dictionary[String, Variant]:
	var out: Dictionary[String, Variant] = {}
	for key: StringName in active_buffs.keys():
		var val: float = float(active_buffs[key])
		if val > 0.0:
			out[String(key)] = val
	return out


func from_dict(data: Dictionary) -> void:
	clear()
	if data.is_empty():
		return
	for raw_k: Variant in data.keys():
		if raw_k is String:
			var bid: StringName = StringName(String(raw_k))
			var val: Variant = data[raw_k]
			if val is float or val is int:
				var hours: float = float(val)
				if not is_nan(hours) and not is_inf(hours) and hours > 0.0:
					active_buffs[bid] = clampf(hours, 0.0, 12.0)
