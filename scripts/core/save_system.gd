extends Node
## Persistência atômica e versionada do estado do jogo (Autoload SaveSystem).
## Nunca sobrescreve o save diretamente: grava em .tmp -> copia anterior para .bak -> promove .tmp.

const SCHEMA_VERSION: int = 1
const DEFAULT_SAVE_PATH: String = "user://cozy_nomad_save.json"

var last_load_source: StringName = &"none"


## Cria um dicionário de estado inicial válido no schema atual.
func create_default_state() -> Dictionary[String, Variant]:
	var state: Dictionary[String, Variant] = {
		"version": SCHEMA_VERSION,
		"saved_at_unix": 0,
		"day": 1,
		"hour": 8.0,
		"weather": "clear",
		"money": 60,
		"needs": {
			"hunger": 100.0,
			"energy": 100.0,
			"comfort": 80.0,
		},
		"player": {
			"position": [0.0, 0.0, 0.0],
			"yaw": 0.0,
			"state": "ON_FOOT",
		},
		"vehicles": {
			"owned": ["bicycle"],
			"active": "bicycle",
			"fuel": 0.0,
		},
		"vibetube": {
			"subscribers": 0,
			"total_views": 0,
			"published_count": 0,
		},
	}
	return state


## Grava o estado de forma atômica (.tmp -> .bak -> arquivo final).
func save_game(state: Dictionary[String, Variant], path: String = DEFAULT_SAVE_PATH) -> Error:
	var normalized: Dictionary[String, Variant] = sanitize_state(state)
	normalized["version"] = SCHEMA_VERSION
	normalized["saved_at_unix"] = int(Time.get_unix_time_from_system())

	var payload: String = JSON.stringify(normalized, "\t")
	var tmp_path: String = path + ".tmp"
	var bak_path: String = path + ".bak"

	var tmp_file: FileAccess = FileAccess.open(tmp_path, FileAccess.WRITE)
	if tmp_file == null:
		return FileAccess.get_open_error()
	tmp_file.store_string(payload)
	tmp_file.flush()
	tmp_file.close()

	var abs_path: String = ProjectSettings.globalize_path(path)
	var abs_tmp: String = ProjectSettings.globalize_path(tmp_path)
	var abs_bak: String = ProjectSettings.globalize_path(bak_path)

	if FileAccess.file_exists(path):
		var copy_err: Error = DirAccess.copy_absolute(abs_path, abs_bak)
		if copy_err != OK:
			DirAccess.remove_absolute(abs_tmp)
			return copy_err
		var remove_err: Error = DirAccess.remove_absolute(abs_path)
		if remove_err != OK:
			DirAccess.remove_absolute(abs_tmp)
			return remove_err

	var rename_err: Error = DirAccess.rename_absolute(abs_tmp, abs_path)
	if rename_err != OK:
		if FileAccess.file_exists(bak_path) and not FileAccess.file_exists(path):
			DirAccess.copy_absolute(abs_bak, abs_path)
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(abs_tmp)
		return rename_err

	Events.save_completed.emit(path)
	return OK


## Carrega o save com leitura defensiva; se corrompido, renomeia para .corrompido e tenta .bak.
func load_game(path: String = DEFAULT_SAVE_PATH) -> Dictionary[String, Variant]:
	if FileAccess.file_exists(path):
		var primary: Dictionary[String, Variant] = _try_read_raw_dict(path)
		if not primary.is_empty():
			last_load_source = &"primary"
			var sanitized: Dictionary[String, Variant] = sanitize_state(migrate_state(primary))
			Events.save_loaded.emit(path)
			return sanitized
		_quarantine_corrupted_file(path)

	var bak_path: String = path + ".bak"
	if FileAccess.file_exists(bak_path):
		var backup: Dictionary[String, Variant] = _try_read_raw_dict(bak_path)
		if not backup.is_empty():
			last_load_source = &"backup"
			var recovered: Dictionary[String, Variant] = sanitize_state(migrate_state(backup))
			Events.save_loaded.emit(path)
			return recovered

	last_load_source = &"default"
	return create_default_state()


## Remove o arquivo de save e seus auxiliares (.tmp, .bak, .corrompido).
func delete_save(path: String = DEFAULT_SAVE_PATH) -> void:
	for candidate: String in [path, path + ".tmp", path + ".bak", path + ".corrompido"]:
		if FileAccess.file_exists(candidate):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(candidate))


## Migra schemas mais antigos para SCHEMA_VERSION preservando dados compatíveis.
func migrate_state(raw: Dictionary[String, Variant]) -> Dictionary[String, Variant]:
	var migrated: Dictionary[String, Variant] = raw.duplicate(true)
	var current_version: int = _as_int(migrated.get("version", 0), 0)
	if current_version < 1:
		migrated["version"] = 1
	return migrated


## Garante tipos e intervalos válidos para cada campo conhecido (leitura defensiva).
func sanitize_state(raw: Dictionary[String, Variant]) -> Dictionary[String, Variant]:
	var result: Dictionary[String, Variant] = create_default_state()
	result["version"] = SCHEMA_VERSION
	result["saved_at_unix"] = maxi(0, _as_int(raw.get("saved_at_unix", 0), 0))
	result["day"] = maxi(1, _as_int(raw.get("day", 1), 1))
	result["hour"] = clampf(_as_float(raw.get("hour", 8.0), 8.0), 0.0, 23.999)

	var weather: String = _as_string(raw.get("weather", "clear"), "clear")
	if weather in ["clear", "cloudy", "rain"]:
		result["weather"] = weather

	result["money"] = maxi(0, _as_int(raw.get("money", 60), 60))

	var raw_needs: Variant = raw.get("needs", null)
	if raw_needs is Dictionary:
		var needs_dict: Dictionary = raw_needs
		var needs_out: Dictionary[String, Variant] = {
			"hunger": clampf(_as_float(needs_dict.get("hunger", 100.0), 100.0), 0.0, 100.0),
			"energy": clampf(_as_float(needs_dict.get("energy", 100.0), 100.0), 0.0, 100.0),
			"comfort": clampf(_as_float(needs_dict.get("comfort", 80.0), 80.0), 0.0, 100.0),
		}
		var raw_buffs: Variant = needs_dict.get("buffs", null)
		if raw_buffs is Dictionary:
			var buffs_out: Dictionary[String, float] = {}
			var bd: Dictionary = raw_buffs
			for bk: Variant in bd.keys():
				if bk is String:
					var rem: float = clampf(_as_float(bd[bk], 0.0), 0.0, 12.0)
					if rem > 0.0:
						buffs_out[String(bk)] = rem
			needs_out["buffs"] = buffs_out
		result["needs"] = needs_out

	var raw_player: Variant = raw.get("player", null)
	if raw_player is Dictionary:
		var player_dict: Dictionary = raw_player
		result["player"] = {
			"position": _sanitize_vec3_array(player_dict.get("position", [0.0, 0.0, 0.0])),
			"yaw": _as_float(player_dict.get("yaw", 0.0), 0.0),
			"state": _as_string(player_dict.get("state", "ON_FOOT"), "ON_FOOT"),
		}

	var raw_vehicles: Variant = raw.get("vehicles", null)
	if raw_vehicles is Dictionary:
		var vehicles_dict: Dictionary = raw_vehicles
		var owned: Array[String] = _sanitize_string_array(vehicles_dict.get("owned", ["bicycle"]))
		if owned.is_empty():
			owned.append("bicycle")
		var active: String = _as_string(vehicles_dict.get("active", owned[0]), owned[0])
		if not owned.has(active):
			active = owned[0]
		var veh_out: Dictionary[String, Variant] = {
			"owned": owned,
			"active": active,
			"fuel": clampf(_as_float(vehicles_dict.get("fuel", 0.0), 0.0), 0.0, 100.0),
		}
		if vehicles_dict.has("car_position"):
			veh_out["car_position"] = _sanitize_vec3_array(vehicles_dict.get("car_position", [0.0, 0.0, 0.0]))
		if vehicles_dict.has("car_yaw"):
			veh_out["car_yaw"] = _as_float(vehicles_dict.get("car_yaw", 0.0), 0.0)
		result["vehicles"] = veh_out

	var raw_vt: Variant = raw.get("vibetube", null)
	if raw_vt is Dictionary:
		var vt_dict: Dictionary = raw_vt
		var vt_out: Dictionary[String, Variant] = {
			"subscribers": maxi(0, _as_int(vt_dict.get("subscribers", 0), 0)),
			"total_views": maxi(0, _as_int(vt_dict.get("total_views", 0), 0)),
			"published_count": maxi(0, _as_int(vt_dict.get("published_count", 0), 0)),
			"total_revenue_earned": maxi(0, _as_int(vt_dict.get("total_revenue_earned", 0), 0)),
			"next_video_seq": maxi(1, _as_int(vt_dict.get("next_video_seq", 1), 1)),
		}
		for opt_key: String in [
			"visited_spots_featured",
			"clips",
			"videos",
			"milestones",
			"daily_history",
			"pending_morning_summary",
			"fulfilled_request_days",
			"pending_item_rewards",
			"next_clip_seq",
			"trends_seed",
			"last_payout_day",
		]:
			if vt_dict.has(opt_key):
				vt_out[opt_key] = vt_dict[opt_key]
		result["vibetube"] = vt_out

	if raw.has("forecast_seed"):
		result["forecast_seed"] = maxi(1, _as_int(raw.get("forecast_seed", WeatherForecast.DEFAULT_SEED), WeatherForecast.DEFAULT_SEED))

	for extra_key: String in ["bicycle", "inventory", "jobs", "journal", "social"]:
		if raw.has(extra_key) and raw[extra_key] is Dictionary:
			result[extra_key] = (raw[extra_key] as Dictionary).duplicate(true)

	if raw.has("camp") and raw["camp"] is Dictionary:
		result["camp"] = _sanitize_camp_dict(raw["camp"] as Dictionary)

	if raw.has("appearance") and raw["appearance"] is Dictionary:
		result["appearance"] = _sanitize_appearance_dict(raw["appearance"] as Dictionary)

	if raw.has("bike_upgrades") and raw["bike_upgrades"] is Dictionary:
		var bu: Dictionary = raw["bike_upgrades"] as Dictionary
		result["bike_upgrades"] = {"pannier": bool(bu.get("pannier", false))}

	var raw_forage: Variant = raw.get("forage", null)
	if raw_forage is Dictionary:
		var fd: Dictionary = raw_forage
		result["forage"] = {
			"day": maxi(1, _as_int(fd.get("day", result["day"]), int(result["day"]))),
			"collected_today": _sanitize_string_array(fd.get("collected_today", [])),
		}

	return result


func _try_read_raw_dict(path: String) -> Dictionary[String, Variant]:
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return {}
	var text: String = file.get_as_text()
	file.close()
	if text.strip_edges().is_empty():
		return {}
	var json := JSON.new()
	if json.parse(text) != OK:
		return {}
	var parsed: Variant = json.data
	if not (parsed is Dictionary):
		return {}
	var untyped: Dictionary = parsed
	if not untyped.has("version"):
		return {}
	var typed: Dictionary[String, Variant] = {}
	for key: Variant in untyped.keys():
		if key is String:
			typed[String(key)] = untyped[key]
	return typed


func _quarantine_corrupted_file(path: String) -> void:
	var corrupt_path: String = path + ".corrompido"
	var abs_path: String = ProjectSettings.globalize_path(path)
	var abs_corrupt: String = ProjectSettings.globalize_path(corrupt_path)
	if FileAccess.file_exists(corrupt_path):
		DirAccess.remove_absolute(abs_corrupt)
	DirAccess.rename_absolute(abs_path, abs_corrupt)


func _as_int(value: Variant, fallback: int) -> int:
	if value is int:
		return int(value)
	if value is float:
		var f: float = float(value)
		if is_nan(f) or is_inf(f):
			return fallback
		return int(f)
	return fallback


func _as_float(value: Variant, fallback: float) -> float:
	if value is float or value is int:
		var f: float = float(value)
		if is_nan(f) or is_inf(f):
			return fallback
		return f
	return fallback


func _as_string(value: Variant, fallback: String) -> String:
	if value is String:
		return String(value)
	return fallback


func _sanitize_vec3_array(value: Variant) -> Array[float]:
	var coords: Array[float] = [0.0, 0.0, 0.0]
	if value is Array:
		var arr: Array = value
		if arr.size() >= 3:
			coords[0] = _as_float(arr[0], 0.0)
			coords[1] = _as_float(arr[1], 0.0)
			coords[2] = _as_float(arr[2], 0.0)
	return coords


func _sanitize_string_array(value: Variant) -> Array[String]:
	var out: Array[String] = []
	if value is Array:
		var arr: Array = value
		for item: Variant in arr:
			if item is String:
				var s: String = String(item)
				if not s.is_empty() and not out.has(s):
					out.append(s)
	return out


func _sanitize_camp_dict(raw_camp: Dictionary) -> Dictionary[String, Variant]:
	var out: Dictionary[String, Variant] = {}
	for k: Variant in raw_camp.keys():
		if k is String:
			var val: Variant = raw_camp[k]
			if val is Dictionary:
				out[String(k)] = (val as Dictionary).duplicate(true)
			elif val is Array:
				out[String(k)] = (val as Array).duplicate(true)
			else:
				out[String(k)] = val
	if out.has("extra_props") and out["extra_props"] is Array:
		var props_out: Array[Dictionary] = []
		for entry: Variant in (out["extra_props"] as Array):
			if not (entry is Dictionary):
				continue
			var pd: Dictionary = entry as Dictionary
			var pid: String = _as_string(pd.get("id", ""), "")
			if pid.is_empty():
				continue
			var pos_xz: Array[float] = [0.0, 0.0]
			var raw_pos: Variant = pd.get("pos", null)
			if raw_pos is Array and (raw_pos as Array).size() >= 2:
				var parr: Array = raw_pos as Array
				pos_xz[0] = _as_float(parr[0], 0.0)
				pos_xz[1] = _as_float(parr[1], 0.0)
			props_out.append({
				"id": pid,
				"pos": pos_xz,
				"yaw": _as_float(pd.get("yaw", 0.0), 0.0),
			})
		out["extra_props"] = props_out
	return out


func _sanitize_appearance_dict(raw_app: Dictionary) -> Dictionary[String, Variant]:
	var raw_data: Variant = raw_app.get("data", null)
	var app_data: AvatarAppearanceData = (
		AvatarAppearanceData.from_dict(raw_data as Dictionary)
		if raw_data is Dictionary
		else AvatarAppearanceData.create_default()
	)
	var unlocked: Array[String] = _sanitize_string_array(raw_app.get("unlocked_cosmetics", []))
	return {
		"data": app_data.to_dict(),
		"unlocked_cosmetics": unlocked,
	}
