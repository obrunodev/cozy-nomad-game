class_name VibeTubeMilestones
extends RefCounted
## Marcos do canal (100 / 500 / 1.000 / 5.000 inscritos) e propostas de permuta desacopladas por item_id + dinheiro.

const STATE_LOCKED: StringName = &"locked"
const STATE_ACTIVE_OFFER: StringName = &"active_offer"
const STATE_COMPLETED: StringName = &"completed"

const MILESTONE_SPECS: Array[Dictionary] = [
	{
		"id": &"ms_100",
		"threshold": 100,
		"brand_name": "Marca Trilha Boa",
		"title": "100 Inscritos · Permuta Trilha Boa",
		"offer_desc": "Oferece $ 60 + 2x Mix de Castanhas + Mochila Mostarda Retrô ao publicar vídeo com tag Culinária na Mata (fogareiro/fogueira).",
		"required_tags": [&"campfire_cooking", &"communal_firepit"],
		"reward_money": 60,
		"reward_item_id": &"trail_mix",
		"reward_item_qty": 2,
		"reward_cosmetic_id": &"mustard_retro",
		"reward_label": "$ 60 + 2x Mix + Mochila Mostarda Retrô",
	},
	{
		"id": &"ms_500",
		"threshold": 500,
		"brand_name": "Lona & Brasa",
		"title": "500 Inscritos · Recebido Lona & Brasa",
		"offer_desc": "Oferece $ 140 + Boné VibeTube + 30% OFF no Varal de Luzinhas ao publicar vídeo com Chuva ou Luz Dourada.",
		"required_tags": [&"rain", &"cozy_shelter_rain", &"golden_hour"],
		"reward_money": 140,
		"reward_item_id": &"vibetube_cap",
		"reward_item_qty": 1,
		"reward_cosmetic_id": &"vibetube_cap",
		"reward_label": "$ 140 + Boné VibeTube + 30% OFF Varal",
	},
	{
		"id": &"ms_1000",
		"threshold": 1000,
		"brand_name": "VibeTube Creators",
		"title": "1.000 Inscritos · Placa 1K & Patrocínio",
		"offer_desc": "Oferece $ 260 + Placa de 1K colocável no acampamento ao publicar vídeo com ponto cênico ou evento raro da mata.",
		"required_tags": [&"lake", &"river", &"overlook", &"deep_forest", &"rare_night_moment"],
		"reward_money": 260,
		"reward_item_id": &"vibetube_plaque",
		"reward_item_qty": 1,
		"reward_cosmetic_id": &"",
		"reward_label": "$ 260 + Placa de 1K VibeTube (decorável)",
	},
	{
		"id": &"ms_5000",
		"threshold": 5000,
		"brand_name": "Expedição Sul",
		"title": "5.000 Inscritos · Patrocínio Máster",
		"offer_desc": "Oferece $ 550 + Selo Patrocinado ao publicar qualquer novo vídeo acima de 5K inscritos.",
		"required_tags": [],
		"reward_money": 550,
		"reward_item_id": &"vibetube_sponsor_gold",
		"reward_item_qty": 1,
		"reward_cosmetic_id": &"",
		"reward_label": "$ 550 + Convite Patrocínio Máster",
	},
]

var states: Dictionary[StringName, StringName] = {}


func _init() -> void:
	reset()


func reset() -> void:
	states.clear()
	for spec: Dictionary in MILESTONE_SPECS:
		states[spec["id"] as StringName] = STATE_LOCKED


func get_state(milestone_id: StringName) -> StringName:
	return states.get(milestone_id, STATE_LOCKED)


## Atualiza marcos atingidos pela contagem de inscritos, retornando os recém-desbloqueados.
func sync_subscribers(subscribers: int) -> Array[StringName]:
	var newly_unlocked: Array[StringName] = []
	for spec: Dictionary in MILESTONE_SPECS:
		var mid: StringName = spec["id"] as StringName
		var req_subs: int = int(spec["threshold"])
		var cur_state: StringName = get_state(mid)
		if cur_state == STATE_LOCKED and subscribers >= req_subs:
			states[mid] = STATE_ACTIVE_OFFER
			newly_unlocked.append(mid)
	return newly_unlocked


## Valida ofertas ativas ao publicar um vídeo; retorna lista de permutas concluídas agora.
func evaluate_published_video(video_tags: Array[StringName], subscribers: int) -> Array[Dictionary]:
	sync_subscribers(subscribers)
	var completed_now: Array[Dictionary] = []
	for spec: Dictionary in MILESTONE_SPECS:
		var mid: StringName = spec["id"] as StringName
		if get_state(mid) != STATE_ACTIVE_OFFER:
			continue
		if _tags_fulfill_offer(video_tags, spec.get("required_tags", []) as Array):
			states[mid] = STATE_COMPLETED
			completed_now.append({
				"id": mid,
				"threshold": int(spec["threshold"]),
				"brand_name": String(spec["brand_name"]),
				"title": String(spec["title"]),
				"reward_money": int(spec["reward_money"]),
				"reward_item_id": spec["reward_item_id"] as StringName,
				"reward_item_qty": int(spec.get("reward_item_qty", 1)),
				"reward_cosmetic_id": spec.get("reward_cosmetic_id", &"") as StringName,
				"reward_label": String(spec["reward_label"]),
			})
	return completed_now


func get_all_status() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for spec: Dictionary in MILESTONE_SPECS:
		var mid: StringName = spec["id"] as StringName
		var entry: Dictionary = spec.duplicate(true)
		entry["state"] = get_state(mid)
		out.append(entry)
	return out


func get_next_threshold(subscribers: int) -> int:
	for spec: Dictionary in MILESTONE_SPECS:
		var thr: int = int(spec["threshold"])
		if subscribers < thr:
			return thr
	return int(MILESTONE_SPECS[MILESTONE_SPECS.size() - 1]["threshold"])


func has_active_offers() -> bool:
	for st: StringName in states.values():
		if st == STATE_ACTIVE_OFFER:
			return true
	return false


func to_dict() -> Dictionary[String, String]:
	var out: Dictionary[String, String] = {}
	for spec: Dictionary in MILESTONE_SPECS:
		var mid: StringName = spec["id"] as StringName
		out[String(mid)] = String(get_state(mid))
	return out


func from_dict(data: Dictionary) -> void:
	reset()
	for spec: Dictionary in MILESTONE_SPECS:
		var mid: StringName = spec["id"] as StringName
		var raw_val: Variant = data.get(String(mid), String(STATE_LOCKED))
		if raw_val is String:
			var st: StringName = StringName(String(raw_val))
			if st == STATE_LOCKED or st == STATE_ACTIVE_OFFER or st == STATE_COMPLETED:
				states[mid] = st


func _tags_fulfill_offer(video_tags: Array[StringName], required_tags: Array) -> bool:
	if required_tags.is_empty():
		return true
	for req_t: Variant in required_tags:
		if video_tags.has(req_t as StringName):
			return true
	return false
