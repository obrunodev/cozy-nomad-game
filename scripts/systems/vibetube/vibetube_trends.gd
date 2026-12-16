class_name VibeTubeTrends
extends RefCounted
## Sorteio determinístico diário de Tema Em Alta (+30% viralização) e Pedido de Inscrito no VibeTube.

const DEFAULT_SEED: int = 202612

const TREND_POOL: Array[Dictionary] = [
	{
		"id": &"trend_rain_shelter",
		"title": "Chuva na Lona",
		"tag": &"cozy_shelter_rain",
		"match_tags": [&"cozy_shelter_rain", &"rain"],
		"description": "Vídeos abrigado ouvindo chuva na barraca ou no carro estão em alta!",
	},
	{
		"id": &"trend_cooking",
		"title": "Culinária na Mata",
		"tag": &"campfire_cooking",
		"match_tags": [&"campfire_cooking", &"communal_firepit", &"perfect_cooking"],
		"description": "Receitas no fogareiro e fogueira estão dominando o algoritmo!",
	},
	{
		"id": &"trend_night_mystery",
		"title": "Mistérios da Noite",
		"tag": &"rare_night_moment",
		"match_tags": [&"rare_night_moment", &"night_vibe", &"fireflies", &"shooting_star", &"cozy_camp_lights"],
		"description": "Audiência quer mistério noturno e luzinhas no acampamento!",
	},
	{
		"id": &"trend_golden_hour",
		"title": "Luz Dourada",
		"tag": &"golden_hour",
		"match_tags": [&"golden_hour", &"timelapse_shot"],
		"description": "Pôr do sol, time-lapse e amanhecer dourado com +30% de chance viral hoje!",
	},
	{
		"id": &"trend_creek_trip",
		"title": "Rolê no Riacho",
		"tag": &"river",
		"match_tags": [&"river", &"lake", &"water", &"fishing_vlog", &"rare_catch"],
		"description": "Clipes na beira do riacho, pescaria ou no Poço da Nascente estão bombando!",
	},
	{
		"id": &"trend_overlook",
		"title": "Horizontes do Vale",
		"tag": &"vista",
		"match_tags": [&"vista", &"overlook", &"timelapse_shot"],
		"description": "Paisagens panorâmicas no Mirante da Serra em destaque hoje!",
	},
]

const REQUEST_POOL: Array[Dictionary] = [
	{
		"id": &"req_lukas_clearing_night",
		"author": "@LukasCamp",
		"text": "Grava um clipe na Clareira da Mata Funda à noite!",
		"required_scenic_ids": [&"clareira_mata_funda"],
		"required_tags": [&"night_vibe", &"rare_night_moment"],
		"require_all_tags": false,
		"bonus_subs": 22,
		"thanks_comment": "VOCÊ REALMENTE FOI NA CLAREIRA À NOITE!! Clipe épico demais, valeu!!",
	},
	{
		"id": &"req_marina_spring_golden",
		"author": "@MarinaTrilha",
		"text": "Mostra o Poço da Nascente na luz dourada do entardecer!",
		"required_scenic_ids": [&"poco_da_nascente"],
		"required_tags": [&"golden_hour"],
		"require_all_tags": false,
		"bonus_subs": 20,
		"thanks_comment": "A luz dourada batendo no Poço da Nascente ficou um quadro, obrigado por gravar!",
	},
	{
		"id": &"req_cafe_rain_cooking",
		"author": "@CafeNaLona",
		"text": "Quero ver você cozinhando no fogareiro com clima de chuva!",
		"required_scenic_ids": [],
		"required_tags": [&"campfire_cooking", &"rain"],
		"require_all_tags": true,
		"bonus_subs": 24,
		"thanks_comment": "Comida quentinha com chuva de fundo!! Atendeu meu pedido com perfeição!",
	},
	{
		"id": &"req_pedro_mirante",
		"author": "@PedroKombi",
		"text": "Sobe até o Mirante da Serra e mostra a vista lá de cima!",
		"required_scenic_ids": [&"mirante_da_serra"],
		"required_tags": [],
		"require_all_tags": false,
		"bonus_subs": 18,
		"thanks_comment": "Que vista absurda do Mirante da Serra! Valeu por atender o pedido!",
	},
	{
		"id": &"req_sofia_shelter_rain",
		"author": "@SofiaASMR",
		"text": "Faz um vídeo abrigado ouvindo a chuva bater na lona!",
		"required_scenic_ids": [],
		"required_tags": [&"cozy_shelter_rain"],
		"require_all_tags": false,
		"bonus_subs": 20,
		"thanks_comment": "Dormi em 5 minutos ouvindo essa chuva na lona, melhor pedido atendido!",
	},
	{
		"id": &"req_beto_bridge",
		"author": "@BetoBike",
		"text": "Mostra a travessia pela Ponte do Riacho no próximo vlog!",
		"required_scenic_ids": [&"ponte_do_riacho"],
		"required_tags": [],
		"require_all_tags": false,
		"bonus_subs": 16,
		"thanks_comment": "A Ponte do Riacho ficou linda no vídeo! Obrigado pela atenção aos inscritos!",
	},
	{
		"id": &"req_gabi_creek_beach",
		"author": "@GabiFogueira",
		"text": "Grava um momento relax na Prainha do Riacho!",
		"required_scenic_ids": [&"prainha_do_riacho"],
		"required_tags": [],
		"require_all_tags": false,
		"bonus_subs": 18,
		"thanks_comment": "A Prainha do Riacho é meu lugar favorito do vale, adorei o take!",
	},
	{
		"id": &"req_caua_rare_sound",
		"author": "@CauaNoturno",
		"text": "Consegue capturar algum som raro da mata à noite?",
		"required_scenic_ids": [],
		"required_tags": [&"rare_night_moment"],
		"require_all_tags": false,
		"bonus_subs": 28,
		"thanks_comment": "NÃO ACREDITO QUE VOCÊ PEGOU ESSE SOM RARO NA GRAVAÇÃO! Lenda!!",
	},
]

var base_seed: int = DEFAULT_SEED
var current_day: int = 1


func _init(seed_value: int = DEFAULT_SEED) -> void:
	set_seed(seed_value)


func set_seed(seed_value: int) -> void:
	base_seed = maxi(1, seed_value)


func get_daily_trend(day: int) -> Dictionary:
	var d: int = maxi(1, day)
	var rng := _make_day_rng(d, 17)
	var idx: int = rng.randi_range(0, TREND_POOL.size() - 1)
	return TREND_POOL[idx].duplicate(true)


func get_daily_request(day: int) -> Dictionary:
	var d: int = maxi(1, day)
	var rng := _make_day_rng(d, 53)
	var idx: int = rng.randi_range(0, REQUEST_POOL.size() - 1)
	return REQUEST_POOL[idx].duplicate(true)


func get_trend_tag(day: int) -> StringName:
	var trend: Dictionary = get_daily_trend(day)
	return trend.get("tag", &"") as StringName


## Verifica se as tags de um vídeo ativam o tema em alta passado (aceitando sinônimos cadastrados).
static func tags_match_trend(video_tags: Array[StringName], active_trend_tag: StringName) -> bool:
	if active_trend_tag.is_empty() or video_tags.is_empty():
		return false
	if video_tags.has(active_trend_tag):
		return true
	for entry: Dictionary in TREND_POOL:
		if (entry["tag"] as StringName) == active_trend_tag:
			var raw_matches: Variant = entry.get("match_tags", [])
			if raw_matches is Array:
				for t: Variant in (raw_matches as Array):
					if video_tags.has(t as StringName):
						return true
			break
	return false


## Valida se um vídeo publicado cumpre o pedido de inscrito do dia informado (ou current_day).
func matches_request(video_tags: Array[StringName], scenic_ids: Array[StringName], day: int = -1) -> bool:
	var target_day: int = current_day if day <= 0 else day
	var req: Dictionary = get_daily_request(target_day)
	var req_spots: Array = req.get("required_scenic_ids", []) as Array
	if not req_spots.is_empty():
		var spot_ok: bool = false
		for sid: Variant in req_spots:
			if scenic_ids.has(sid as StringName):
				spot_ok = true
				break
		if not spot_ok:
			return false

	var req_tags: Array = req.get("required_tags", []) as Array
	if not req_tags.is_empty():
		var require_all: bool = bool(req.get("require_all_tags", false))
		if require_all:
			for t: Variant in req_tags:
				if not video_tags.has(t as StringName):
					return false
		else:
			var any_ok: bool = false
			for t: Variant in req_tags:
				if video_tags.has(t as StringName):
					any_ok = true
					break
			if not any_ok:
				return false
	return true


## Sugere um título criativo e natural com base nas tags e pontos cênicos dos clipes selecionados.
static func suggest_video_title(
	selected_clips: Array[ClipData],
	style: StringName = &"balanced",
	active_trend_tag: StringName = &""
) -> String:
	if selected_clips.is_empty():
		return "Diário Nômade na Estrada"

	var all_tags: Array[StringName] = []
	var spot_name: String = ""
	var has_rare: bool = false
	for c: ClipData in selected_clips:
		if c.has_rare_night_event:
			has_rare = true
		if spot_name.is_empty() and not c.scenic_spot_id.is_empty():
			spot_name = NomadJournal.get_scenic_spot_name(c.scenic_spot_id)
		for t: StringName in c.tags:
			if not all_tags.has(t):
				all_tags.append(t)

	var lead: String = "Rolê Nômade"
	if all_tags.has(&"timelapse_shot"):
		lead = "Time-Lapse do Vale"
	elif all_tags.has(&"tripod_vlog"):
		lead = "Vlog no Cantinho"
	elif all_tags.has(&"cozy_camp_lights"):
		lead = "Cantinho Iluminado"
	elif all_tags.has(&"shooting_star"):
		lead = "Estrela Cadente"
	elif all_tags.has(&"camp_pet"):
		lead = "Pipoca no Vale"
	elif all_tags.has(&"camping_community"):
		lead = "Noite com Campistas"
	elif all_tags.has(&"rare_catch"):
		lead = "Pesca Rara"
	elif all_tags.has(&"fishing_vlog"):
		lead = "Pescaria Tranquila"
	elif all_tags.has(&"cozy_shelter_rain"):
		lead = "Chuva na Lona"
	elif all_tags.has(&"fireflies"):
		lead = "Noite dos Vagalumes"
	elif all_tags.has(&"rain") and all_tags.has(&"night_vibe"):
		lead = "Noite de Chuva"
	elif all_tags.has(&"golden_hour"):
		lead = "Luz Dourada"
	elif all_tags.has(&"night_vibe"):
		lead = "Noite na Mata"
	elif all_tags.has(&"campfire_cooking"):
		lead = "Cozinhando na Mata"
	elif all_tags.has(&"rain"):
		lead = "Dia Chuvoso no Vale"
	elif all_tags.has(&"road_trip"):
		lead = "Pé na Estrada"

	var place: String = ""
	if not spot_name.is_empty():
		place = " no %s" % spot_name
		if spot_name.begins_with("Clareira") or spot_name.begins_with("Ponte") or spot_name.begins_with("Prainha"):
			place = " na %s" % spot_name
	elif all_tags.has(&"campfire_cooking"):
		place = " no Acampamento"
	elif all_tags.has(&"communal_firepit"):
		place = " na Fogueira Coletiva"
	else:
		place = " pelo Camping"

	var suffix: String = ""
	if has_rare:
		suffix = " + Som Estranho na Mata"
	elif style == &"asmr":
		suffix = " (ASMR da Natureza)"
	elif style == &"adventure":
		suffix = " — Aventura no Vale!"
	elif tags_match_trend(all_tags, active_trend_tag):
		suffix = " [Em Alta]"

	return "%s%s%s" % [lead, place, suffix]


func _make_day_rng(day: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (base_seed * 104729) ^ (day * 2654435761) ^ (salt * 7919)
	var _warmup: int = rng.randi()
	return rng
