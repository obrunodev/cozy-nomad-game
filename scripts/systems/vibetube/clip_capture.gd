class_name ClipCapture
extends Node
## Analisa a cena ao redor do jogador em 1ª pessoa (viewfinder) e grava Clipes com tags automáticas.

var simulator: VibeTubeSimulator = VibeTubeSimulator.new()

var _world: ValleyWorld = null
var _player: PlayerController = null
var _camp: CampManager = null
var _lighting: WorldLighting = null
var _weather: WeatherSystem = null
var _ambience: AmbienceDirector = null
var _clip_seq: int = 1


func setup(
	world: ValleyWorld,
	player: PlayerController,
	camp: CampManager,
	lighting: WorldLighting,
	weather: WeatherSystem,
	ambience: AmbienceDirector
) -> void:
	_world = world
	_player = player
	_camp = camp
	_lighting = lighting
	_weather = weather
	_ambience = ambience


## Avalia em tempo real o que está sendo enquadrado no viewfinder (tags + pontuação estimada).
func inspect_current_frame() -> Dictionary:
	var tags: Array[StringName] = []
	var labels: Array[String] = []
	var points: float = 10.0
	var scenic_id: StringName = &""
	var has_rare: bool = false

	if _player == null or not is_instance_valid(_player):
		return {"tags": tags, "labels": labels, "points": points, "scenic_id": scenic_id, "has_rare": false}

	var pos: Vector3 = _player.global_position

	# 1) Ponto cênico próximo
	if _world != null:
		for spot: ScenicSpot in _world.scenic_nodes:
			if pos.distance_to(spot.global_position) <= spot.spot_radius + 14.0:
				scenic_id = spot.spot_id
				labels.append(spot.display_name)
				points += 24.0
				for t: StringName in spot.tags:
					if not tags.has(t):
						tags.append(t)
				break

	# 2) Acampamento (barraca e fogareiro)
	if _camp != null:
		if _camp.active_tent != null and is_instance_valid(_camp.active_tent):
			if pos.distance_to(_camp.active_tent.global_position) <= 14.0:
				tags.append(&"camp_tent")
				labels.append("Acampamento")
				points += 14.0
		if _camp.active_stove != null and is_instance_valid(_camp.active_stove):
			if pos.distance_to(_camp.active_stove.global_position) <= 12.0:
				tags.append(&"campfire_cooking")
				labels.append("Fogareiro Aceso")
				points += 16.0

	# 3) Clima e horário (golden hour / noite / chuva / abrigo na chuva)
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
		elif _lighting.is_night():
			tags.append(&"night_vibe")
			labels.append("Noite na Mata")
			points += 12.0

	# 4) Evento noturno raro ativo (grande boost!)
	if _ambience != null and _ambience.is_rare_event_recent(16.0):
		tags.append(&"rare_night_moment")
		tags.append(_ambience.last_rare_event_id)
		labels.append("Som Raro da Mata!")
		points += 34.0
		has_rare = true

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

	return {
		"tags": tags,
		"labels": labels,
		"points": points,
		"scenic_id": scenic_id,
		"has_rare": has_rare,
	}


## Captura um clipe real com as tags detectadas no quadro atual e adiciona à galeria.
func capture_clip() -> ClipData:
	var info: Dictionary = inspect_current_frame()
	var clip := ClipData.new()
	clip.clip_id = StringName("clip_%d" % _clip_seq)
	_clip_seq += 1
	clip.day_captured = _lighting.day_count if _lighting != null else 1
	clip.hour_captured = _lighting.hour if _lighting != null else 12.0
	clip.scenic_spot_id = info["scenic_id"] as StringName
	clip.base_points = float(info["points"])
	clip.has_rare_night_event = bool(info["has_rare"])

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
