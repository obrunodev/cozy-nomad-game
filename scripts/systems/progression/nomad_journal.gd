class_name NomadJournal
extends RefCounted
## Álbum de coleção e progresso do nômade (lógica pura e serializável, 100% testável headless).

const PHASE1_TARGET_SUBSCRIBERS: int = 1000
const PHASE1_TARGET_MONEY: int = 450
const PHASE1_TARGET_SPOTS: int = 3
const PHASE1_TARGET_NIGHTS: int = 2
const PHASE1_GOAL_MILESTONE_ID: StringName = &"phase1_road_ready"

const SPOT_IDS: Array[StringName] = [
	&"poco_da_nascente",
	&"ponte_do_riacho",
	&"mirante_da_serra",
	&"prainha_do_riacho",
	&"clareira_mata_funda",
]

const SPOT_NAMES: Dictionary[StringName, String] = {
	&"poco_da_nascente": "Poço da Nascente",
	&"ponte_do_riacho": "Ponte do Riacho",
	&"mirante_da_serra": "Mirante da Serra",
	&"prainha_do_riacho": "Prainha do Riacho",
	&"clareira_mata_funda": "Clareira da Mata Funda",
}

const SPOT_CONDITION_IDS: Array[StringName] = [&"clear", &"rain", &"night"]
const SPOT_CONDITION_NAMES: Dictionary[StringName, String] = {
	&"clear": "Sol",
	&"rain": "Chuva",
	&"night": "Noite",
}

const NIGHT_SOUND_IDS: Array[StringName] = [
	&"owl_call",
	&"distant_animal",
	&"branch_snap",
	&"subtle_footsteps",
]

const NIGHT_SOUND_NAMES: Dictionary[StringName, String] = {
	&"owl_call": "Piado de Coruja",
	&"distant_animal": "Animal na Mata",
	&"branch_snap": "Galho Quebrando",
	&"subtle_footsteps": "Passos na Folhagem",
}

const RECIPE_IDS: Array[StringName] = [
	&"hot_ramen",
	&"camp_beans",
	&"mushroom_stew",
	&"warm_tea",
	&"morning_coffee",
	&"berry_herb_tea",
	&"roasted_marshmallow",
	&"grilled_fish",
]

const RECIPE_NAMES: Dictionary[StringName, String] = {
	&"hot_ramen": "Lámen Quente de Trilha",
	&"camp_beans": "Feijão de Acampamento",
	&"mushroom_stew": "Ensopado de Cogumelos",
	&"warm_tea": "Chá Quente de Ervas",
	&"morning_coffee": "Café Coado da Manhã",
	&"berry_herb_tea": "Chá de Amoras & Ervas",
	&"roasted_marshmallow": "Marshmallow na Brasa",
	&"grilled_fish": "Peixe Grelhado na Brasa",
}

const FISH_IDS: Array[StringName] = [
	&"fish_lambari",
	&"fish_tilapia",
	&"fish_trout",
	&"fish_catfish",
	&"fish_golden_carp",
]

const FISH_NAMES: Dictionary[StringName, String] = {
	&"fish_lambari": "Lambari Prateado",
	&"fish_tilapia": "Tilápia do Riacho",
	&"fish_trout": "Truta da Nascente",
	&"fish_catfish": "Bagre Noturno",
	&"fish_golden_carp": "Carpa Dourada",
}

const LOT_IDS: Array[StringName] = [
	&"lote_01",
	&"lote_02",
	&"lote_03",
	&"lote_04",
	&"lote_05",
	&"lote_06",
	&"lote_07",
]

const LOT_NAMES: Dictionary[StringName, String] = {
	&"lote_01": "Lote 01 · Deck do Redário",
	&"lote_02": "Lote 02 · Pinhal Oeste",
	&"lote_03": "Lote 03 · Deck do Bosque",
	&"lote_04": "Lote 04 · Vista da Nascente",
	&"lote_05": "Lote 05 · Coração do Pinhal",
	&"lote_06": "Lote 06 · Deck Ribeirinho",
	&"lote_07": "Lote 07 · Clareira da Mata",
}

var spots_conditions: Dictionary[StringName, Array] = {}
var night_sounds_heard: Array[StringName] = []
var recipes_cooked: Array[StringName] = []
var recipes_mastered: Array[StringName] = []
var lots_slept: Array[StringName] = []
var fish_caught: Array[StringName] = []
var fish_best_cm: Dictionary[StringName, float] = {}
var milestones: Array[StringName] = []
var nights_slept: int = 0


func clear() -> void:
	spots_conditions.clear()
	night_sounds_heard.clear()
	recipes_cooked.clear()
	recipes_mastered.clear()
	lots_slept.clear()
	fish_caught.clear()
	fish_best_cm.clear()
	milestones.clear()
	nights_slept = 0


func discover_spot(spot_id: StringName) -> bool:
	if spot_id.is_empty():
		return false
	if spots_conditions.has(spot_id):
		return false
	var empty_conds: Array[StringName] = []
	spots_conditions[spot_id] = empty_conds
	return true


func record_spot_condition(spot_id: StringName, condition: StringName) -> bool:
	if spot_id.is_empty() or not SPOT_CONDITION_IDS.has(condition):
		return false
	if not spots_conditions.has(spot_id):
		var init_conds: Array[StringName] = []
		spots_conditions[spot_id] = init_conds
	var arr: Array = spots_conditions[spot_id]
	if arr.has(condition):
		return false
	arr.append(condition)
	return true


func has_spot_condition(spot_id: StringName, condition: StringName) -> bool:
	if not spots_conditions.has(spot_id):
		return false
	return spots_conditions[spot_id].has(condition)


func is_spot_discovered(spot_id: StringName) -> bool:
	return spots_conditions.has(spot_id)


func get_discovered_spot_count() -> int:
	var count: int = 0
	for sid: StringName in SPOT_IDS:
		if spots_conditions.has(sid):
			count += 1
	for extra_sid: StringName in spots_conditions.keys():
		if not SPOT_IDS.has(extra_sid):
			count += 1
	return count


func record_night_sound(sound_id: StringName) -> bool:
	if sound_id.is_empty() or not NIGHT_SOUND_IDS.has(sound_id):
		return false
	if night_sounds_heard.has(sound_id):
		return false
	night_sounds_heard.append(sound_id)
	return true


func record_recipe_cooked(recipe_id: StringName, mastered: bool = false) -> bool:
	if recipe_id.is_empty():
		return false
	var unlocked: bool = false
	if not recipes_cooked.has(recipe_id):
		recipes_cooked.append(recipe_id)
		unlocked = true
	if mastered and not recipes_mastered.has(recipe_id):
		recipes_mastered.append(recipe_id)
		unlocked = true
	return unlocked


func record_recipe_mastered(recipe_id: StringName) -> bool:
	return record_recipe_cooked(recipe_id, true)


func record_lot_slept(lot_id: StringName) -> bool:
	if lot_id.is_empty():
		return false
	if lots_slept.has(lot_id):
		return false
	lots_slept.append(lot_id)
	return true


func record_night_slept() -> int:
	nights_slept += 1
	return nights_slept


func get_effective_nights_slept() -> int:
	return maxi(nights_slept, lots_slept.size())


func record_fish_caught(fish_id: StringName, size_cm: float = 0.0) -> bool:
	if fish_id.is_empty():
		return false
	if size_cm > 0.0 and not is_nan(size_cm) and not is_inf(size_cm):
		fish_best_cm[fish_id] = maxf(float(fish_best_cm.get(fish_id, 0.0)), size_cm)
	if fish_caught.has(fish_id):
		return false
	fish_caught.append(fish_id)
	return true


func get_fish_best_cm(fish_id: StringName) -> float:
	return float(fish_best_cm.get(fish_id, 0.0))


func record_milestone(milestone_id: StringName) -> bool:
	if milestone_id.is_empty():
		return false
	if milestones.has(milestone_id):
		return false
	milestones.append(milestone_id)
	return true


func get_progress_counts() -> Dictionary:
	var spots_discovered: int = get_discovered_spot_count()
	var cond_done: int = 0
	for sid: StringName in SPOT_IDS:
		if spots_conditions.has(sid):
			var arr: Array = spots_conditions[sid]
			for c: StringName in SPOT_CONDITION_IDS:
				if arr.has(c):
					cond_done += 1
	var cond_total: int = SPOT_IDS.size() * SPOT_CONDITION_IDS.size()
	var sounds_done: int = night_sounds_heard.size()
	var recipes_done: int = recipes_cooked.size()
	var lots_done: int = lots_slept.size()
	var fish_done: int = 0
	for fid: StringName in FISH_IDS:
		if fish_caught.has(fid):
			fish_done += 1

	var total_possible: int = (
		SPOT_IDS.size()
		+ cond_total
		+ NIGHT_SOUND_IDS.size()
		+ RECIPE_IDS.size()
		+ LOT_IDS.size()
		+ FISH_IDS.size()
	)
	var total_unlocked: int = (
		mini(spots_discovered, SPOT_IDS.size())
		+ cond_done
		+ mini(sounds_done, NIGHT_SOUND_IDS.size())
		+ mini(recipes_done, RECIPE_IDS.size())
		+ mini(lots_done, LOT_IDS.size())
		+ fish_done
	)

	return {
		"spots_discovered": spots_discovered,
		"spots_total": SPOT_IDS.size(),
		"spots_conditions_done": cond_done,
		"spots_conditions_total": cond_total,
		"night_sounds_done": sounds_done,
		"night_sounds_total": NIGHT_SOUND_IDS.size(),
		"recipes_done": recipes_done,
		"recipes_total": RECIPE_IDS.size(),
		"lots_done": lots_done,
		"lots_total": LOT_IDS.size(),
		"fish_done": fish_done,
		"fish_total": FISH_IDS.size(),
		"total_unlocked": total_unlocked,
		"total_possible": total_possible,
	}


func completion_ratio() -> float:
	var counts: Dictionary = get_progress_counts()
	var possible: int = int(counts["total_possible"])
	if possible <= 0:
		return 0.0
	return clampf(float(counts["total_unlocked"]) / float(possible), 0.0, 1.0)


func evaluate_phase1_goal(subscribers: int, money: int) -> Dictionary:
	var subs_val: int = maxi(0, subscribers)
	var money_val: int = maxi(0, money)
	var subs_ok: bool = subs_val >= PHASE1_TARGET_SUBSCRIBERS
	var money_ok: bool = money_val >= PHASE1_TARGET_MONEY
	var channel_or_money_ok: bool = subs_ok or money_ok
	var spots_count: int = get_discovered_spot_count()
	var spots_ok: bool = spots_count >= PHASE1_TARGET_SPOTS
	var nights_count: int = get_effective_nights_slept()
	var nights_ok: bool = nights_count >= PHASE1_TARGET_NIGHTS
	var completed: bool = channel_or_money_ok and spots_ok and nights_ok
	return {
		"completed": completed,
		"subscribers": subs_val,
		"target_subscribers": PHASE1_TARGET_SUBSCRIBERS,
		"subscribers_ok": subs_ok,
		"money": money_val,
		"target_money": PHASE1_TARGET_MONEY,
		"money_ok": money_ok,
		"channel_or_money_ok": channel_or_money_ok,
		"spots_discovered": spots_count,
		"target_spots": PHASE1_TARGET_SPOTS,
		"spots_ok": spots_ok,
		"nights_slept": nights_count,
		"target_nights": PHASE1_TARGET_NIGHTS,
		"nights_ok": nights_ok,
	}


static func get_scenic_spot_name(spot_id: StringName) -> String:
	return String(SPOT_NAMES.get(spot_id, String(spot_id)))


static func get_night_sound_name(sound_id: StringName) -> String:
	return String(NIGHT_SOUND_NAMES.get(sound_id, String(sound_id)))


static func get_recipe_name(recipe_id: StringName) -> String:
	return String(RECIPE_NAMES.get(recipe_id, String(recipe_id)))


static func get_lot_name(lot_id: StringName) -> String:
	return String(LOT_NAMES.get(lot_id, String(lot_id)))


static func get_fish_name(fish_id: StringName) -> String:
	return String(FISH_NAMES.get(fish_id, String(fish_id)))


func to_dict() -> Dictionary[String, Variant]:
	var spots_out: Dictionary[String, Variant] = {}
	for sid: StringName in spots_conditions.keys():
		var conds_out: Array[String] = []
		var raw_arr: Array = spots_conditions[sid]
		for c: Variant in raw_arr:
			var c_str: String = String(c)
			if not c_str.is_empty() and not conds_out.has(c_str):
				conds_out.append(c_str)
		spots_out[String(sid)] = conds_out

	var fish_cm_out: Dictionary[String, float] = {}
	for fid: StringName in fish_best_cm.keys():
		var cm: float = float(fish_best_cm[fid])
		if cm > 0.0 and not is_nan(cm) and not is_inf(cm):
			fish_cm_out[String(fid)] = snappedf(cm, 0.1)

	var out: Dictionary[String, Variant] = {
		"spots_conditions": spots_out,
		"night_sounds_heard": _sn_array_to_strings(night_sounds_heard),
		"recipes_cooked": _sn_array_to_strings(recipes_cooked),
		"recipes_mastered": _sn_array_to_strings(recipes_mastered),
		"lots_slept": _sn_array_to_strings(lots_slept),
		"fish_caught": _sn_array_to_strings(fish_caught),
		"fish_best_cm": fish_cm_out,
		"milestones": _sn_array_to_strings(milestones),
		"nights_slept": nights_slept,
	}
	return out


func from_dict(data: Dictionary) -> void:
	clear()
	if data.is_empty():
		return

	var raw_spots: Variant = data.get("spots_conditions", null)
	if raw_spots is Dictionary:
		var spots_dict: Dictionary = raw_spots as Dictionary
		for raw_key: Variant in spots_dict.keys():
			if not (raw_key is String):
				continue
			var sid: StringName = StringName(String(raw_key))
			if sid.is_empty():
				continue
			var cond_list: Array[StringName] = []
			var raw_val: Variant = spots_dict[raw_key]
			if raw_val is Array:
				for item: Variant in (raw_val as Array):
					if item is String:
						var cname: StringName = StringName(String(item))
						if SPOT_CONDITION_IDS.has(cname) and not cond_list.has(cname):
							cond_list.append(cname)
			spots_conditions[sid] = cond_list

	_load_sn_array(data.get("night_sounds_heard", []), night_sounds_heard, NIGHT_SOUND_IDS)
	_load_sn_array(data.get("recipes_cooked", []), recipes_cooked, [])
	_load_sn_array(data.get("recipes_mastered", []), recipes_mastered, [])
	_load_sn_array(data.get("lots_slept", []), lots_slept, [])
	_load_sn_array(data.get("fish_caught", []), fish_caught, [])
	var raw_fish_cm: Variant = data.get("fish_best_cm", null)
	if raw_fish_cm is Dictionary:
		var fdict: Dictionary = raw_fish_cm as Dictionary
		for raw_fid: Variant in fdict.keys():
			if raw_fid is String:
				var fid_sn: StringName = StringName(String(raw_fid))
				var raw_val: Variant = fdict[raw_fid]
				if not fid_sn.is_empty() and (raw_val is float or raw_val is int):
					var cm_val: float = float(raw_val)
					if cm_val > 0.0 and not is_nan(cm_val) and not is_inf(cm_val):
						fish_best_cm[fid_sn] = snappedf(cm_val, 0.1)
	_load_sn_array(data.get("milestones", []), milestones, [])

	var raw_nights: Variant = data.get("nights_slept", 0)
	if raw_nights is int or raw_nights is float:
		nights_slept = maxi(0, int(raw_nights))
	nights_slept = maxi(nights_slept, lots_slept.size())


func _sn_array_to_strings(arr: Array[StringName]) -> Array[String]:
	var out: Array[String] = []
	for item: StringName in arr:
		var s: String = String(item)
		if not s.is_empty() and not out.has(s):
			out.append(s)
	return out


func _load_sn_array(raw: Variant, target: Array[StringName], allowed: Array[StringName]) -> void:
	if not (raw is Array):
		return
	for item: Variant in (raw as Array):
		if item is String:
			var sn: StringName = StringName(String(item))
			if sn.is_empty():
				continue
			if not allowed.is_empty() and not allowed.has(sn):
				continue
			if not target.has(sn):
				target.append(sn)
