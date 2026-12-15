class_name FishingSystem
extends RefCounted
## Motor puro e determinístico de pesca relaxante (catálogo de espécies, pesos por hora/clima,
## validação espacial da boia na água e simulação cozy da puxada). 100% testável headless.

const ROD_ITEM_ID: StringName = &"fishing_rod"
const ROD_PRICE: int = 90

const SPOT_SPRING_POND: StringName = &"poco_da_nascente"
const SPOT_CREEK_BEACH: StringName = &"prainha_do_riacho"

const FISH_LAMBARI: StringName = &"fish_lambari"
const FISH_TILAPIA: StringName = &"fish_tilapia"
const FISH_TROUT: StringName = &"fish_trout"
const FISH_CATFISH: StringName = &"fish_catfish"
const FISH_GOLDEN_CARP: StringName = &"fish_golden_carp"

const FISH_GROUP_IDS: Array[StringName] = [
	FISH_LAMBARI,
	FISH_TILAPIA,
	FISH_TROUT,
	FISH_CATFISH,
	FISH_GOLDEN_CARP,
]

const TENSION_SAFE_MIN: float = 0.12
const TENSION_SAFE_MAX: float = 0.88
const TENSION_SWEET_MIN: float = 0.24
const TENSION_SWEET_MAX: float = 0.76
const MAX_OVERLOAD_SEC: float = 1.65
const MAX_SLACK_SEC: float = 5.0
const CATCH_RELEASE_COMFORT_BONUS: float = 8.0

const SPECIES_SPECS: Array[Dictionary] = [
	{
		"id": FISH_LAMBARI,
		"name": "Lambari Prateado",
		"rarity": &"common",
		"rarity_label": "Comum",
		"price": 14,
		"min_cm": 10.0,
		"max_cm": 18.0,
		"tension_mult": 0.88,
	},
	{
		"id": FISH_TILAPIA,
		"name": "Tilápia do Riacho",
		"rarity": &"common",
		"rarity_label": "Comum",
		"price": 22,
		"min_cm": 22.0,
		"max_cm": 38.0,
		"tension_mult": 1.00,
	},
	{
		"id": FISH_TROUT,
		"name": "Truta da Nascente",
		"rarity": &"uncommon",
		"rarity_label": "Incomum",
		"price": 34,
		"min_cm": 28.0,
		"max_cm": 46.0,
		"tension_mult": 1.12,
	},
	{
		"id": FISH_CATFISH,
		"name": "Bagre Noturno",
		"rarity": &"uncommon",
		"rarity_label": "Incomum",
		"price": 38,
		"min_cm": 34.0,
		"max_cm": 58.0,
		"tension_mult": 1.15,
	},
	{
		"id": FISH_GOLDEN_CARP,
		"name": "Carpa Dourada",
		"rarity": &"rare",
		"rarity_label": "Rara",
		"price": 65,
		"min_cm": 42.0,
		"max_cm": 72.0,
		"tension_mult": 1.24,
	},
]

var reel_progress: float = 0.0
var reel_tension: float = 0.34
var reel_overload_sec: float = 0.0
var reel_slack_sec: float = 0.0
var reel_state: StringName = &"idle"
var active_catch: Dictionary = {}

var _rng: RandomNumberGenerator = RandomNumberGenerator.new()


func _init(seed_value: int = 202615) -> void:
	_rng.seed = seed_value


func set_seed(seed_value: int) -> void:
	_rng.seed = seed_value


static func get_species_spec(fish_id: StringName) -> Dictionary:
	for spec: Dictionary in SPECIES_SPECS:
		if (spec["id"] as StringName) == fish_id:
			return spec
	return {}


static func get_species_name(fish_id: StringName) -> String:
	var spec: Dictionary = get_species_spec(fish_id)
	return String(spec.get("name", String(fish_id)))


static func get_species_names_map() -> Dictionary[StringName, String]:
	var out: Dictionary[StringName, String] = {}
	for spec: Dictionary in SPECIES_SPECS:
		out[spec["id"] as StringName] = String(spec["name"])
	return out


static func get_sell_prices_map() -> Dictionary[StringName, int]:
	var out: Dictionary[StringName, int] = {}
	for spec: Dictionary in SPECIES_SPECS:
		out[spec["id"] as StringName] = int(spec["price"])
	return out


static func create_fish_item_data() -> Array[ItemData]:
	var out: Array[ItemData] = []
	for spec: Dictionary in SPECIES_SPECS:
		out.append(ItemData.make(
			spec["id"] as StringName,
			String(spec["name"]),
			ItemData.ItemCategory.INGREDIENT,
			int(spec["price"])
		))
	return out


static func is_rare_species(fish_id: StringName) -> bool:
	return fish_id == FISH_GOLDEN_CARP or fish_id == FISH_TROUT


static func is_night_catfish_window(hour: float) -> bool:
	var h: float = fposmod(hour, 24.0)
	return h >= 19.0 or h <= 5.0


static func is_golden_hour(hour: float) -> bool:
	var h: float = fposmod(hour, 24.0)
	return (h >= 5.5 and h <= 7.5) or (h >= 17.0 and h <= 19.2)


static func get_species_weights(spot_id: StringName, hour: float, weather_id: StringName) -> Dictionary[StringName, float]:
	var h: float = fposmod(hour, 24.0)
	var night_cat: bool = is_night_catfish_window(h)
	var is_day: bool = h >= 6.0 and h <= 18.5
	var is_morning: bool = h >= 5.5 and h <= 10.5
	var golden: bool = is_golden_hour(h)
	var is_rain: bool = weather_id == &"rain"
	var is_pond: bool = spot_id == SPOT_SPRING_POND

	var w_lambari: float = 36.0 if night_cat else (42.0 if is_pond else 50.0)
	var w_tilapia: float = (34.0 if is_pond else 44.0) if is_day else (0.0 if night_cat else 10.0)
	var w_trout: float = (32.0 if (is_morning or golden) else 10.0) if is_pond else (5.0 if (is_morning or golden) else 0.0)
	var w_catfish: float = (44.0 if is_rain else 38.0) if night_cat else 0.0
	var w_carp: float = 2.5 + (22.0 if golden else 0.0) + (24.0 if is_rain else 0.0)

	var weights: Dictionary[StringName, float] = {
		FISH_LAMBARI: w_lambari,
		FISH_TILAPIA: w_tilapia,
		FISH_TROUT: w_trout,
		FISH_CATFISH: w_catfish,
		FISH_GOLDEN_CARP: w_carp,
	}
	return weights


func roll_bite_wait_seconds(rng: RandomNumberGenerator = null) -> float:
	var active_rng: RandomNumberGenerator = rng if rng != null else _rng
	return active_rng.randf_range(3.0, 9.0)


func roll_catch(
	spot_id: StringName,
	hour: float,
	weather_id: StringName,
	rng: RandomNumberGenerator = null
) -> Dictionary:
	var active_rng: RandomNumberGenerator = rng if rng != null else _rng
	var weights: Dictionary[StringName, float] = get_species_weights(spot_id, hour, weather_id)

	var total_w: float = 0.0
	for fid: StringName in FISH_GROUP_IDS:
		total_w += maxf(0.0, float(weights.get(fid, 0.0)))

	var chosen_id: StringName = FISH_LAMBARI
	if total_w > 0.0001:
		var pick: float = active_rng.randf() * total_w
		var accum: float = 0.0
		for fid: StringName in FISH_GROUP_IDS:
			var w: float = maxf(0.0, float(weights.get(fid, 0.0)))
			if w <= 0.0:
				continue
			accum += w
			if pick <= accum:
				chosen_id = fid
				break

	var spec: Dictionary = get_species_spec(chosen_id)
	var min_cm: float = float(spec.get("min_cm", 12.0))
	var max_cm: float = float(spec.get("max_cm", 20.0))
	var t_cm: float = (active_rng.randf() + active_rng.randf()) * 0.5
	var size_cm: float = snappedf(lerpf(min_cm, max_cm, t_cm), 0.1)

	return {
		"fish_id": chosen_id,
		"display_name": String(spec.get("name", "Peixe")),
		"rarity": spec.get("rarity", &"common") as StringName,
		"rarity_label": String(spec.get("rarity_label", "Comum")),
		"sell_price": int(spec.get("price", 14)),
		"size_cm": size_cm,
		"tension_mult": float(spec.get("tension_mult", 1.0)),
		"is_rare": is_rare_species(chosen_id),
	}


func start_reel(fish_info: Dictionary = {}) -> void:
	active_catch = fish_info.duplicate(true)
	reel_progress = 0.18
	reel_tension = 0.34
	reel_overload_sec = 0.0
	reel_slack_sec = 0.0
	reel_state = &"reeling"


func reset_reel() -> void:
	reel_progress = 0.0
	reel_tension = 0.34
	reel_overload_sec = 0.0
	reel_slack_sec = 0.0
	reel_state = &"idle"
	active_catch.clear()


func step_reel(delta: float, pulling: bool) -> Dictionary:
	if reel_state != &"reeling" or delta <= 0.0 or is_nan(delta) or is_inf(delta):
		return get_reel_snapshot()

	var d: float = minf(delta, 0.25)
	var t_mult: float = clampf(float(active_catch.get("tension_mult", 1.0)), 0.75, 1.35)

	if pulling:
		reel_slack_sec = maxf(0.0, reel_slack_sec - d * 2.0)
		reel_tension = clampf(reel_tension + 0.30 * t_mult * d, 0.0, 1.0)
		if reel_tension <= TENSION_SAFE_MAX:
			reel_progress = clampf(reel_progress + (0.31 / sqrt(t_mult)) * d, 0.0, 1.0)
			reel_overload_sec = maxf(0.0, reel_overload_sec - d * 1.5)
		else:
			reel_progress = clampf(reel_progress + 0.08 * d, 0.0, 1.0)
			if reel_tension >= 0.96:
				reel_overload_sec += d
	else:
		reel_tension = clampf(reel_tension - 0.52 * d, 0.0, 1.0)
		reel_overload_sec = maxf(0.0, reel_overload_sec - d * 2.0)
		if reel_tension >= 0.14:
			reel_progress = clampf(reel_progress - 0.015 * d, 0.0, 1.0)
		else:
			reel_progress = clampf(reel_progress - 0.08 * d, 0.0, 1.0)
			reel_slack_sec += d

	if reel_progress >= 1.0:
		reel_progress = 1.0
		reel_state = &"caught"
	elif reel_overload_sec >= MAX_OVERLOAD_SEC or reel_slack_sec >= MAX_SLACK_SEC:
		reel_state = &"escaped"

	return get_reel_snapshot()


func get_reel_snapshot() -> Dictionary:
	return {
		"state": reel_state,
		"progress": reel_progress,
		"tension": reel_tension,
		"in_sweet_zone": reel_tension >= TENSION_SWEET_MIN and reel_tension <= TENSION_SWEET_MAX,
		"in_safe_zone": reel_tension >= TENSION_SAFE_MIN and reel_tension <= TENSION_SAFE_MAX,
	}


## Detecta se o jogador está numa margem válida do Poço da Nascente ou Prainha do Riacho
## e calcula um ponto seguro na água (2.5–6.0 m) com water_distance < -1.0 e fora do vão da ponte.
static func find_fishing_cast_point(
	layout: ValleyLayout,
	surface_mask: SurfaceMask,
	player_pos: Vector3,
	aim_forward: Vector3
) -> Dictionary:
	var fail := {"valid": false}
	if layout == null:
		return fail

	var px: float = player_pos.x
	var pz: float = player_pos.z
	if not layout.is_inside_fence(px, pz, 0.5):
		return fail
	if layout.is_under_bridge_span(px, pz, -0.5, 2.0):
		return fail
	if player_pos.y > ValleyLayout.WATER_Y + 3.4 or player_pos.y < ValleyLayout.WATER_Y - 0.35:
		return fail

	var wdist_player: float = layout.water_distance(px, pz)
	if wdist_player < -0.45 or wdist_player > 5.4:
		return fail

	if surface_mask != null:
		var surf: int = surface_mask.get_surface_at(px, pz)
		if surf == SurfaceMask.SurfaceType.CAMP_PAD_OR_BUILDING or surf == SurfaceMask.SurfaceType.ASPHALT:
			return fail

	var spot_id: StringName = &""
	var spot_name: String = ""
	var p2 := Vector2(px, pz)
	if p2.distance_to(ValleyLayout.LAKE_CENTER) <= ValleyLayout.LAKE_RADIUS + 6.8:
		spot_id = SPOT_SPRING_POND
		spot_name = "Poço da Nascente"
	elif pz >= ValleyLayout.BRIDGE_Z + 8.0 and pz <= ValleyLayout.FENCE_MAX_Z - 2.0:
		spot_id = SPOT_CREEK_BEACH
		spot_name = "Prainha do Riacho"
	else:
		return fail

	var fwd2 := Vector2(aim_forward.x, aim_forward.z)
	if fwd2.length_squared() < 0.001:
		fwd2 = Vector2(0.0, -1.0)
	fwd2 = fwd2.normalized()

	var dists: Array[float] = [4.2, 3.4, 5.0, 2.7, 5.8]
	var front_angles: Array[float] = [0.0, 0.26, -0.26, 0.52, -0.52, 0.78, -0.78]
	for ang_off: float in front_angles:
		var dir: Vector2 = fwd2.rotated(ang_off)
		for dist: float in dists:
			var cand := p2 + dir * dist
			if _is_valid_bobber_water_point(layout, cand.x, cand.y):
				return _build_cast_result(spot_id, spot_name, p2, cand)

	# Se o jogador estiver de costas ou muito paralelo à margem, busca a direção válida mais próxima da água
	var best_cand := Vector2.ZERO
	var best_score: float = 1e9
	for step_i: int in 24:
		var ang: float = float(step_i) * (TAU / 24.0)
		var dir: Vector2 = fwd2.rotated(ang)
		for dist: float in dists:
			var cand := p2 + dir * dist
			if _is_valid_bobber_water_point(layout, cand.x, cand.y):
				var turn_pen: float = (1.0 - fwd2.dot(dir)) * 1.4
				var dist_pen: float = absf(dist - 4.2) * 0.35
				var depth_bonus: float = clampf(layout.water_distance(cand.x, cand.y), -6.5, -1.0) * 0.55
				var score: float = turn_pen + dist_pen + depth_bonus
				if score < best_score:
					best_score = score
					best_cand = cand

	if best_score < 1e8:
		return _build_cast_result(spot_id, spot_name, p2, best_cand)
	return fail


static func _is_valid_bobber_water_point(layout: ValleyLayout, bx: float, bz: float) -> bool:
	if absf(bx) >= ValleyLayout.HALF_SIZE - 4.0 or absf(bz) >= ValleyLayout.HALF_SIZE - 4.0:
		return false
	if layout.is_under_bridge_span(bx, bz, -0.5, 2.0):
		return false
	return layout.water_distance(bx, bz) < -1.0


static func _build_cast_result(
	spot_id: StringName, spot_name: String, player_xz: Vector2, bobber_xz: Vector2
) -> Dictionary:
	var dir2: Vector2 = (bobber_xz - player_xz).normalized()
	var target_yaw: float = atan2(-dir2.x, -dir2.y)
	return {
		"valid": true,
		"spot_id": spot_id,
		"spot_name": spot_name,
		"bobber_pos": Vector3(bobber_xz.x, ValleyLayout.WATER_Y, bobber_xz.y),
		"target_yaw": target_yaw,
	}
