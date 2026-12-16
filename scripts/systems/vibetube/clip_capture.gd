class_name ClipCapture
extends Node
## Analisa o enquadramento real da câmera em 1ª pessoa (dot + raycast WORLD_SOLID), grava Clipes e miniaturas 256x144.

const FRAMING_PERFECT_DOT: float = 0.72
const FRAMING_MIN_DOT: float = 0.25
const FRAMING_BONUS_MULT: float = 1.25
const PERFECT_COOK_WINDOW_SEC: float = 15.0
const FISHING_CATCH_WINDOW_SEC: float = 20.0

var simulator: VibeTubeSimulator = VibeTubeSimulator.new()
var thumbnail_dir: String = ThumbnailCache.DEFAULT_DIR

var _world: ValleyWorld = null
var _player: PlayerController = null
var _camp: CampManager = null
var _lighting: WorldLighting = null
var _weather: WeatherSystem = null
var _ambience: AmbienceDirector = null
var _juice: AtmosphereJuice = null
var _visitor_manager: VisitorCampManager = null
var _clip_seq: int = 1
var _perfect_cook_remaining: float = 0.0
var _perfect_cook_recipe_id: StringName = &""
var _fishing_catch_remaining: float = 0.0
var _last_caught_fish_id: StringName = &""
var _last_caught_fish_name: String = ""
var _last_caught_is_rare: bool = false


func setup(
	world: ValleyWorld,
	player: PlayerController,
	camp: CampManager,
	lighting: WorldLighting,
	weather: WeatherSystem,
	ambience: AmbienceDirector,
	juice: AtmosphereJuice = null
) -> void:
	_world = world
	_player = player
	_camp = camp
	_lighting = lighting
	_weather = weather
	_ambience = ambience
	_juice = juice


func set_atmosphere_juice(juice: AtmosphereJuice) -> void:
	_juice = juice


func set_visitor_manager(visitor_manager: VisitorCampManager) -> void:
	_visitor_manager = visitor_manager


func sync_sequence_from_simulator() -> void:
	_clip_seq = maxi(_clip_seq, simulator.next_clip_seq)


func _process(delta: float) -> void:
	step_cooking_window(delta)
	step_fishing_window(delta)


func step_cooking_window(delta: float) -> void:
	if _perfect_cook_remaining > 0.0 and delta > 0.0:
		_perfect_cook_remaining = maxf(0.0, _perfect_cook_remaining - delta)


func step_fishing_window(delta: float) -> void:
	if _fishing_catch_remaining > 0.0 and delta > 0.0:
		_fishing_catch_remaining = maxf(0.0, _fishing_catch_remaining - delta)


func mark_perfect_cook_window(recipe_id: StringName = &"", duration_sec: float = PERFECT_COOK_WINDOW_SEC) -> void:
	_perfect_cook_recipe_id = recipe_id
	_perfect_cook_remaining = maxf(0.0, duration_sec)


func is_perfect_cook_window_active() -> bool:
	return _perfect_cook_remaining > 0.0


func mark_fishing_catch_window(
	fish_id: StringName,
	fish_name: String = "",
	is_rare: bool = false,
	duration_sec: float = FISHING_CATCH_WINDOW_SEC
) -> void:
	_last_caught_fish_id = fish_id
	_last_caught_fish_name = fish_name if not fish_name.is_empty() else FishingSystem.get_species_name(fish_id)
	_last_caught_is_rare = is_rare or FishingSystem.is_rare_species(fish_id)
	_fishing_catch_remaining = maxf(0.0, duration_sec)


func is_fishing_catch_window_active() -> bool:
	return _fishing_catch_remaining > 0.0


## Avalia em tempo real o que está sendo enquadrado no viewfinder (ângulo, oclusão WORLD_SOLID, tags e pontos).
func inspect_current_frame(camera_override: Camera3D = null) -> Dictionary:
	var tags: Array[StringName] = []
	var labels: Array[String] = []
	var points: float = 10.0
	var scenic_id: StringName = &""
	var has_rare: bool = false
	var best_dot: float = -1.0
	var framing_perfect: bool = false
	var framing_blocked: bool = false

	if _player == null or not is_instance_valid(_player):
		return {
			"tags": tags,
			"labels": labels,
			"points": points,
			"scenic_id": scenic_id,
			"has_rare": false,
			"framing_dot": -1.0,
			"framing_perfect": false,
			"framing_bonus": 1.0,
			"framing_blocked": false,
		}

	var cam_info: Dictionary = _resolve_camera_ray_basis(camera_override)
	var cam_origin: Vector3 = cam_info["origin"] as Vector3
	var cam_forward: Vector3 = cam_info["forward"] as Vector3
	var pos: Vector3 = cam_origin if camera_override != null else _player.global_position
	var exclude_rids: Array[RID] = _collect_player_exclude_rids()
	var space: PhysicsDirectSpaceState3D = _player.get_world_3d().direct_space_state if _player.get_world_3d() != null else null

	# 1) Ponto cênico próximo com checagem real de enquadramento + linha de visão livre
	if _world != null:
		for spot: ScenicSpot in _world.scenic_nodes:
			if pos.distance_to(spot.global_position) <= spot.spot_radius + 14.0:
				var targets: Array[Vector3] = _get_scenic_focus_targets(spot)
				var eval: Dictionary = _evaluate_targets(cam_origin, cam_forward, targets, space, exclude_rids, 2.2)
				var spot_dist_xz: float = Vector2(pos.x - spot.global_position.x, pos.z - spot.global_position.z).length()
				var dot_val: float = float(eval["dot"])
				if spot_dist_xz < 0.85 and cam_forward.y > -0.65 and not bool(eval["blocked"]):
					dot_val = maxf(dot_val, 0.55)
				if bool(eval["blocked"]) and dot_val >= FRAMING_MIN_DOT:
					framing_blocked = true
				if not bool(eval["visible"]) or dot_val < FRAMING_MIN_DOT:
					continue

				scenic_id = spot.spot_id
				labels.append(spot.display_name)
				points += 24.0
				for t: StringName in spot.tags:
					if not tags.has(t):
						tags.append(t)
				best_dot = maxf(best_dot, dot_val)
				if dot_val >= FRAMING_PERFECT_DOT:
					framing_perfect = true
				break

	# 2) Acampamento (barraca e fogareiro) com checagem real de enquadramento + oclusão
	if _camp != null:
		if _camp.active_tent != null and is_instance_valid(_camp.active_tent):
			var tent_pos: Vector3 = _camp.active_tent.global_position + Vector3(0.0, 0.72, 0.0)
			if pos.distance_to(_camp.active_tent.global_position) <= 14.0:
				var inside_tent: bool = _player.is_sheltered and pos.distance_to(_camp.active_tent.global_position) < 2.2
				if inside_tent and cam_forward.y > -0.75:
					tags.append(&"camp_tent")
					labels.append("Acampamento")
					points += 14.0
					best_dot = maxf(best_dot, 0.60)
				else:
					var eval_tent: Dictionary = _evaluate_targets(cam_origin, cam_forward, [tent_pos], space, exclude_rids, 0.8)
					var t_dot: float = float(eval_tent["dot"])
					if bool(eval_tent["blocked"]) and t_dot >= FRAMING_MIN_DOT:
						framing_blocked = true
					if bool(eval_tent["visible"]) and t_dot >= FRAMING_MIN_DOT:
						tags.append(&"camp_tent")
						labels.append("Acampamento")
						points += 14.0
						best_dot = maxf(best_dot, t_dot)
						if t_dot >= FRAMING_PERFECT_DOT:
							framing_perfect = true

		if _camp.active_stove != null and is_instance_valid(_camp.active_stove):
			var stove_pos: Vector3 = _camp.active_stove.global_position + Vector3(0.0, 0.45, 0.0)
			if pos.distance_to(_camp.active_stove.global_position) <= 12.0:
				var eval_stove: Dictionary = _evaluate_targets(cam_origin, cam_forward, [stove_pos], space, exclude_rids, 0.7)
				var s_dot: float = float(eval_stove["dot"])
				if bool(eval_stove["blocked"]) and s_dot >= FRAMING_MIN_DOT:
					framing_blocked = true
				if bool(eval_stove["visible"]) and s_dot >= FRAMING_MIN_DOT:
					tags.append(&"campfire_cooking")
					labels.append("Fogareiro Aceso")
					points += 16.0
					best_dot = maxf(best_dot, s_dot)
					if s_dot >= FRAMING_PERFECT_DOT:
						framing_perfect = true

	# 2b) Fogueira Coletiva da área de Convivência
	var firepit_pos := Vector3(-18.5, ValleyLayout.CONVIVENCIA_Y + 0.45, 20.5)
	if pos.distance_to(firepit_pos) <= 15.0:
		var eval_fp: Dictionary = _evaluate_targets(cam_origin, cam_forward, [firepit_pos], space, exclude_rids, 1.2)
		var fp_dot: float = float(eval_fp["dot"])
		if bool(eval_fp["blocked"]) and fp_dot >= FRAMING_MIN_DOT:
			framing_blocked = true
		if bool(eval_fp["visible"]) and fp_dot >= FRAMING_MIN_DOT:
			tags.append(&"communal_firepit")
			labels.append("Fogueira Coletiva")
			points += 15.0
			best_dot = maxf(best_dot, fp_dot)
			if fp_dot >= FRAMING_PERFECT_DOT:
				framing_perfect = true

	# 2c) Campistas visitantes e Mascote Pipoca (vida social no camping!)
	if _visitor_manager != null and is_instance_valid(_visitor_manager):
		var visitor_targets: Array[Vector3] = []
		for npc: CampVisitorNPC in _visitor_manager.get_visitors():
			if is_instance_valid(npc) and not npc.is_sleeping_in_tent:
				if pos.distance_to(npc.global_position) <= 16.0:
					visitor_targets.append(npc.global_position + Vector3(0.0, 1.15, 0.0))
		if not visitor_targets.is_empty():
			var eval_vis: Dictionary = _evaluate_targets(cam_origin, cam_forward, visitor_targets, space, exclude_rids, 0.9)
			var vis_dot: float = float(eval_vis["dot"])
			if bool(eval_vis["blocked"]) and vis_dot >= FRAMING_MIN_DOT:
				framing_blocked = true
			if bool(eval_vis["visible"]) and vis_dot >= FRAMING_MIN_DOT:
				tags.append(&"camping_community")
				labels.append("Campistas do Vale")
				points += 15.0
				best_dot = maxf(best_dot, vis_dot)
				if vis_dot >= FRAMING_PERFECT_DOT:
					framing_perfect = true

		var pet: CampPet = _visitor_manager.camp_pet
		if pet != null and is_instance_valid(pet) and pos.distance_to(pet.global_position) <= 14.0:
			var eval_pet: Dictionary = _evaluate_targets(
				cam_origin, cam_forward, [pet.global_position + Vector3(0.0, 0.35, 0.0)], space, exclude_rids, 0.6
			)
			var pet_dot: float = float(eval_pet["dot"])
			if bool(eval_pet["blocked"]) and pet_dot >= FRAMING_MIN_DOT:
				framing_blocked = true
			if bool(eval_pet["visible"]) and pet_dot >= FRAMING_MIN_DOT:
				tags.append(&"camp_pet")
				labels.append("Mascote Pipoca")
				points += 20.0
				best_dot = maxf(best_dot, pet_dot)
				if pet_dot >= FRAMING_PERFECT_DOT:
					framing_perfect = true

	# 2d) Props personalizáveis (Varal de Luzinhas & Placa 1K)
	if _camp != null and is_instance_valid(_camp):
		var lights: Node3D = _camp.get_placed_extra_prop(&"camp_lights")
		if lights is CampLights and (lights as CampLights).is_lit() and pos.distance_to(lights.global_position) <= 18.0:
			var eval_l: Dictionary = _evaluate_targets(cam_origin, cam_forward, [lights.global_position + Vector3(0.0, 1.75, 0.0)], space, exclude_rids, 1.4)
			if bool(eval_l["visible"]) and float(eval_l["dot"]) >= FRAMING_MIN_DOT:
				tags.append(&"cozy_camp_lights")
				labels.append("Varal de Luzinhas")
				points += 16.0
				best_dot = maxf(best_dot, float(eval_l["dot"]))
		var plaque: Node3D = _camp.get_placed_extra_prop(&"vibetube_plaque")
		if plaque != null and pos.distance_to(plaque.global_position) <= 12.0:
			var eval_pl: Dictionary = _evaluate_targets(cam_origin, cam_forward, [plaque.global_position + Vector3(0.0, 0.68, 0.0)], space, exclude_rids, 0.8)
			if bool(eval_pl["visible"]) and float(eval_pl["dot"]) >= FRAMING_MIN_DOT:
				tags.append(&"vibetube_plaque")
				labels.append("Placa 1K VibeTube")
				points += 12.0
				best_dot = maxf(best_dot, float(eval_pl["dot"]))

	if is_perfect_cook_window_active():
		var near_cook: bool = (
			tags.has(&"campfire_cooking")
			or tags.has(&"communal_firepit")
			or pos.distance_to(firepit_pos) <= 14.0
			or (_camp != null and _camp.active_stove != null and is_instance_valid(_camp.active_stove) and pos.distance_to(_camp.active_stove.global_position) <= 14.0)
		)
		if near_cook:
			if not tags.has(&"perfect_cooking"):
				tags.append(&"perfect_cooking")
			labels.append("Culinária Perfeita ★")
			points += 18.0

	var is_actively_fishing: bool = _player.current_state == PlayerController.PlayerState.FISHING
	var recent_catch: bool = is_fishing_catch_window_active()
	if is_actively_fishing or recent_catch:
		if not tags.has(&"fishing_vlog"):
			tags.append(&"fishing_vlog")
		labels.append("Vlog de Pesca")
		points += 20.0
		if is_actively_fishing:
			best_dot = maxf(best_dot, 0.74)
			framing_perfect = true
		if recent_catch and _last_caught_is_rare:
			if not tags.has(&"rare_catch"):
				tags.append(&"rare_catch")
			labels.append("★ Pesca Rara: %s!" % _last_caught_fish_name)
			points += 34.0
			has_rare = true

	# 3) Clima e horário (golden hour + sol no horizonte / noite / chuva / abrigo na chuva)
	if _weather != null:
		if _weather.current_weather == WeatherSystem.WeatherKind.RAIN:
			tags.append(&"rain")
			labels.append("Chuva")
			points += 15.0
			if _player.is_sheltered:
				tags.append(&"cozy_shelter_rain")
				labels.append("Chuva no Abrigo")
				points += 20.0
		elif _weather.current_weather == WeatherSystem.WeatherKind.CLOUDY:
			tags.append(&"mist")
			labels.append("Neblina")
			points += 8.0

	if _lighting != null:
		if _lighting.is_golden_hour():
			tags.append(&"golden_hour")
			labels.append("Luz Dourada")
			points += 16.0
			if _world != null and _world.sun_light != null:
				var sun_dir: Vector3 = _world.sun_light.global_transform.basis.z.normalized()
				var sun_target: Vector3 = cam_origin + sun_dir * 70.0
				var eval_sun: Dictionary = _evaluate_targets(cam_origin, cam_forward, [sun_target], space, exclude_rids, 2.0)
				var sun_dot: float = float(eval_sun["dot"])
				if bool(eval_sun["visible"]) and sun_dot >= FRAMING_PERFECT_DOT:
					framing_perfect = true
					best_dot = maxf(best_dot, sun_dot)
		elif _lighting.is_night():
			tags.append(&"night_vibe")
			labels.append("Noite na Mata")
			points += 12.0

	# 4) Evento noturno raro ativo + Vagalumes + Estrela Cadente (grande boost!)
	if _ambience != null and _ambience.is_rare_event_recent(16.0):
		tags.append(&"rare_night_moment")
		tags.append(_ambience.last_rare_event_id)
		labels.append("Som Raro da Mata!")
		points += 34.0
		has_rare = true

	if _juice != null and _juice.is_fireflies_active():
		var ff_targets: Array[Vector3] = []
		for ff_pos: Vector3 in _juice.get_firefly_cluster_positions():
			if pos.distance_to(ff_pos) <= 26.0:
				ff_targets.append(ff_pos)
		if not ff_targets.is_empty():
			var eval_ff: Dictionary = _evaluate_targets(cam_origin, cam_forward, ff_targets, space, exclude_rids, 1.8)
			var ff_dot: float = float(eval_ff["dot"])
			if bool(eval_ff["blocked"]) and ff_dot >= FRAMING_MIN_DOT:
				framing_blocked = true
			if bool(eval_ff["visible"]) and ff_dot >= FRAMING_MIN_DOT:
				tags.append(&"fireflies")
				labels.append("Vagalumes")
				points += 22.0
				best_dot = maxf(best_dot, ff_dot)
				if ff_dot >= FRAMING_PERFECT_DOT:
					framing_perfect = true

	if _juice != null and _juice.is_shooting_star_recent(AtmosphereJuice.SHOOTING_STAR_WINDOW_SEC):
		if not _player.is_sheltered or cam_forward.y > -0.25:
			tags.append(&"shooting_star")
			labels.append("★ Estrela Cadente!")
			points += 45.0
			has_rare = true
			if cam_forward.y >= 0.15:
				framing_perfect = true

	# 5) Veículo/estrada
	if _world != null and _world.get_surface_mask() != null:
		var surf: int = _world.get_surface_mask().get_surface_at(pos.x, pos.z)
		if surf == SurfaceMask.SurfaceType.ASPHALT or surf == SurfaceMask.SurfaceType.DIRT_ROAD:
			tags.append(&"road_trip")
			labels.append("Na Estrada")
			points += 9.0

	if tags.is_empty():
		tags.append(&"nature_walk")
		labels.append("Paisagem do Vale")

	var framing_bonus: float = FRAMING_BONUS_MULT if framing_perfect else 1.0
	if framing_perfect:
		points = roundf(points * framing_bonus)

	return {
		"tags": tags,
		"labels": labels,
		"points": points,
		"scenic_id": scenic_id,
		"has_rare": has_rare,
		"framing_dot": best_dot,
		"framing_perfect": framing_perfect,
		"framing_bonus": framing_bonus,
		"framing_blocked": framing_blocked,
	}


## Captura uma miniatura 256x144 do viewport atual (retorna "" em headless).
func capture_thumbnail(clip_id: StringName) -> String:
	if DisplayServer.get_name() == "headless":
		return ""
	var vp: Viewport = get_viewport()
	return ThumbnailCache.capture_viewport_thumbnail(
		vp, clip_id, simulator.get_active_thumbnail_paths(), thumbnail_dir
	)


## Captura um clipe real com as tags, bônus de enquadramento e miniatura do quadro atual.
func capture_clip(camera_override: Camera3D = null) -> ClipData:
	sync_sequence_from_simulator()
	return _commit_captured_info(inspect_current_frame(camera_override))


## Captura um clipe gravado pelo Tripé de Celular (Vlog 3ª Pessoa ou Time-Lapse).
func capture_tripod_clip(mode: StringName, tripod_cam: Camera3D) -> ClipData:
	sync_sequence_from_simulator()
	var info: Dictionary = inspect_current_frame(tripod_cam)
	var tags: Array = info["tags"] as Array
	var labels: Array = info["labels"] as Array
	var points: float = float(info["points"])
	if mode == CampTripod.MODE_VLOG:
		if not tags.has(&"tripod_vlog"):
			tags.append(&"tripod_vlog")
		labels.insert(0, "Vlog no Tripé")
		points += 28.0
		if _player != null and is_instance_valid(_player) and tripod_cam != null and is_instance_valid(tripod_cam):
			var fwd: Vector3 = (tripod_cam.global_transform.basis.z * -1.0).normalized()
			var p_dir: Vector3 = (_player.global_position + Vector3(0.0, 1.0, 0.0) - tripod_cam.global_position).normalized()
			if fwd.dot(p_dir) >= 0.45:
				info["framing_bonus"] = maxf(float(info.get("framing_bonus", 1.0)), 1.15)
	elif mode == CampTripod.MODE_TIMELAPSE:
		if not tags.has(&"timelapse_shot"):
			tags.append(&"timelapse_shot")
		labels.insert(0, "Time-Lapse do Vale")
		points += 30.0
		info["framing_bonus"] = maxf(float(info.get("framing_bonus", 1.0)), 1.15)
	info["points"] = points
	return _commit_captured_info(info)


func _commit_captured_info(info: Dictionary) -> ClipData:
	var clip := ClipData.new()
	clip.clip_id = StringName("clip_%d" % _clip_seq)
	_clip_seq += 1
	simulator.next_clip_seq = _clip_seq
	clip.day_captured = _lighting.day_count if _lighting != null else 1
	clip.hour_captured = _lighting.hour if _lighting != null else 12.0
	clip.scenic_spot_id = info["scenic_id"] as StringName
	clip.base_points = float(info["points"])
	clip.has_rare_night_event = bool(info["has_rare"])
	clip.framing_bonus = float(info.get("framing_bonus", 1.0))
	clip.thumbnail_path = capture_thumbnail(clip.clip_id)

	var raw_tags: Array = info["tags"] as Array
	for t: Variant in raw_tags:
		clip.tags.append(t as StringName)

	var raw_labels: Array = info["labels"] as Array
	var parts: PackedStringArray = PackedStringArray()
	for idx: int in mini(raw_labels.size(), 2):
		parts.append(String(raw_labels[idx]))
	clip.label = " · ".join(parts) if not parts.is_empty() else "Clipe da Viagem"

	simulator.add_clip(clip)
	Events.clip_captured.emit(clip.clip_id, clip.base_points)
	return clip


func _resolve_camera_ray_basis(camera_override: Camera3D = null) -> Dictionary:
	if _player == null:
		return {"origin": Vector3.ZERO, "forward": Vector3.FORWARD}
	var cam: Camera3D = camera_override if (camera_override != null and is_instance_valid(camera_override)) else _player.camera
	if cam != null and is_instance_valid(cam) and cam.is_inside_tree():
		return {
			"origin": cam.global_position,
			"forward": (cam.global_transform.basis.z * -1.0).normalized(),
		}
	return {
		"origin": _player.global_position + Vector3(0.0, PlayerController.EYE_HEIGHT_FOOT, 0.0),
		"forward": _player.get_aim_forward().normalized(),
	}


func _collect_player_exclude_rids() -> Array[RID]:
	var out: Array[RID] = []
	if _player != null:
		out.append(_player.get_rid())
		if _player.active_bike is CollisionObject3D:
			out.append((_player.active_bike as CollisionObject3D).get_rid())
		if _player.active_vehicle is CollisionObject3D:
			out.append((_player.active_vehicle as CollisionObject3D).get_rid())
	return out


func _get_scenic_focus_targets(spot: ScenicSpot) -> Array[Vector3]:
	var sign_pt: Vector3 = spot.global_position + Vector3(0.0, 1.2, 0.0)
	var out: Array[Vector3] = [sign_pt]
	match spot.spot_id:
		&"poco_da_nascente":
			out.append(Vector3(ValleyLayout.LAKE_CENTER.x, ValleyLayout.WATER_Y + 0.8, ValleyLayout.LAKE_CENTER.y))
		&"ponte_do_riacho":
			out.append(Vector3(
				(ValleyLayout.BRIDGE_WEST_X + ValleyLayout.BRIDGE_EAST_X) * 0.5,
				ValleyLayout.BRIDGE_DECK_Y + 0.6,
				ValleyLayout.BRIDGE_Z
			))
		&"mirante_da_serra":
			out.append(Vector3(ValleyLayout.OVERLOOK_POS.x - 4.8, ValleyLayout.OVERLOOK_Y + 0.8, ValleyLayout.OVERLOOK_POS.y - 3.4))
			out.append(Vector3(20.0, 5.0, -30.0))
		&"prainha_do_riacho":
			var rx: float = _world.layout.river_center_x(47.0) if (_world != null and _world.layout != null) else 29.0
			out.append(Vector3(rx, ValleyLayout.WATER_Y + 0.5, 47.0))
		&"clareira_mata_funda":
			out.append(Vector3(66.0, spot.global_position.y + 1.0, -14.0))
	return out


func _evaluate_targets(
	cam_origin: Vector3,
	cam_forward: Vector3,
	targets: Array[Vector3],
	space: PhysicsDirectSpaceState3D,
	exclude_rids: Array[RID],
	target_margin: float
) -> Dictionary:
	var best_dot: float = -1.0
	var any_visible: bool = false
	var any_blocked: bool = false

	for target_pos: Vector3 in targets:
		var delta_vec: Vector3 = target_pos - cam_origin
		var dist: float = delta_vec.length()
		var dot_val: float = 1.0 if dist < 0.05 else cam_forward.dot(delta_vec / dist)
		var occluded: bool = false
		if space != null and dist > 0.35:
			var query := PhysicsRayQueryParameters3D.create(cam_origin, target_pos, PhysicsLayers.WORLD_SOLID, exclude_rids)
			query.hit_from_inside = false
			var hit: Dictionary = space.intersect_ray(query)
			if not hit.is_empty():
				var hit_pos: Vector3 = hit["position"] as Vector3
				if cam_origin.distance_to(hit_pos) < maxf(dist - target_margin, 0.25):
					occluded = true

		if occluded:
			any_blocked = true
		else:
			any_visible = true
			best_dot = maxf(best_dot, dot_val)

	if not any_visible and not targets.is_empty():
		var fallback_vec: Vector3 = targets[0] - cam_origin
		if fallback_vec.length() > 0.05:
			best_dot = cam_forward.dot(fallback_vec.normalized())

	return {
		"visible": any_visible,
		"blocked": any_blocked and not any_visible,
		"dot": best_dot,
	}
