class_name VisitorSchedule
extends RefCounted
## Lógica pura e determinística dos campistas visitantes rotativos, mini-pedidos, diálogos e estado do mascote Pipoca.

const DEFAULT_SEED: int = 202616
const PET_COMFORT_GAIN: float = 12.0
const PET_TREAT_ITEMS: Array[StringName] = [&"pet_treat", &"fish_lambari", &"fish_tilapia"]

enum Period {
	MORNING = 0,
	AFTERNOON = 1,
	EVENING_FIREPIT = 2,
	NIGHT_TENT = 3,
}

const ALL_LOT_IDS: Array[StringName] = [
	&"lote_01",
	&"lote_02",
	&"lote_03",
	&"lote_04",
	&"lote_05",
	&"lote_06",
	&"lote_07",
]

const VISITOR_PROFILES: Array[Dictionary] = [
	{
		"id": &"leo",
		"name": "Leo do Violão",
		"role": "Músico nômade",
		"hat_style": &"beanie",
		"hat_color": Color(0.74, 0.34, 0.22),
		"prop_kind": &"guitar",
		"jacket": Color(0.78, 0.42, 0.22),
		"pants": Color(0.24, 0.28, 0.38),
		"boots": Color(0.32, 0.20, 0.14),
		"skin": Color(0.88, 0.72, 0.58),
		"hair": Color(0.20, 0.14, 0.10),
		"tent_primary": Color(0.82, 0.42, 0.24),
		"tent_trim": Color(0.58, 0.28, 0.16),
		"preferred_poi": &"ponte_do_riacho",
		"has_backpack": false,
		"request": {
			"item_id": &"firewood",
			"item_label": "Lenha Seca",
			"qty": 2,
			"reward_money": 24,
			"reward_subs": 22,
			"prompt": "Ficamos sem lenha seca pro som na fogueira! Se me trouxer 2 Lenhas Secas, pago $ 24 e marco seu canal no meu grupo!",
			"thanks": "Valeu demais pela lenha! Hoje o violão vai longe — já indiquei seu VibeTube pra galera!",
		},
	},
	{
		"id": &"bia",
		"name": "Bia Fotógrafa",
		"role": "Criadora de trilhas",
		"hat_style": &"headband",
		"hat_color": Color(0.22, 0.62, 0.58),
		"prop_kind": &"camera",
		"jacket": Color(0.24, 0.54, 0.52),
		"pants": Color(0.46, 0.42, 0.34),
		"boots": Color(0.24, 0.19, 0.15),
		"skin": Color(0.76, 0.56, 0.42),
		"hair": Color(0.14, 0.11, 0.10),
		"tent_primary": Color(0.26, 0.58, 0.62),
		"tent_trim": Color(0.18, 0.38, 0.44),
		"preferred_poi": &"mirante_da_serra",
		"has_backpack": true,
		"request": {
			"item_id": &"coffee_grounds",
			"item_label": "Café Moído Especial",
			"qty": 1,
			"reward_money": 28,
			"reward_subs": 32,
			"prompt": "Subi cedo pro mirante e acabou meu café! Me traz 1 Café Moído Especial? Pago $ 28 e faço um shoutout do seu VibeTube!",
			"thanks": "Salvou meu amanhecer fotográfico!! Acabei de postar uma collab marcando seu canal!",
		},
	},
	{
		"id": &"marta",
		"name": "Dona Marta",
		"role": "Colecionadora de chás",
		"hat_style": &"sun_hat",
		"hat_color": Color(0.84, 0.74, 0.52),
		"prop_kind": &"none",
		"jacket": Color(0.56, 0.28, 0.42),
		"pants": Color(0.22, 0.24, 0.32),
		"boots": Color(0.30, 0.22, 0.18),
		"skin": Color(0.86, 0.70, 0.58),
		"hair": Color(0.78, 0.78, 0.80),
		"tent_primary": Color(0.62, 0.34, 0.48),
		"tent_trim": Color(0.44, 0.22, 0.34),
		"preferred_poi": &"poco_da_nascente",
		"has_backpack": false,
		"request": {
			"item_id": &"wild_herb",
			"item_label": "Ervas para Chá",
			"qty": 2,
			"reward_money": 26,
			"reward_subs": 24,
			"prompt": "Esqueci ervas pro meu chá da noite — se me trouxer 2 Ervas para Chá te pago $ 26 e divulgo seu VibeTube no meu grupo!",
			"thanks": "Que aroma maravilhoso! Obrigado, querido(a) — já mandei seu canal pro clube das trilhas!",
		},
	},
	{
		"id": &"tonho",
		"name": "Seu Tonho",
		"role": "Pescador raiz",
		"hat_style": &"bucket_hat",
		"hat_color": Color(0.52, 0.54, 0.36),
		"prop_kind": &"none",
		"jacket": Color(0.46, 0.48, 0.32),
		"pants": Color(0.32, 0.27, 0.22),
		"boots": Color(0.18, 0.22, 0.20),
		"skin": Color(0.78, 0.58, 0.44),
		"hair": Color(0.56, 0.56, 0.58),
		"tent_primary": Color(0.34, 0.52, 0.34),
		"tent_trim": Color(0.72, 0.58, 0.24),
		"preferred_poi": &"prainha_do_riacho",
		"has_backpack": false,
		"request": {
			"item_id": &"forest_mushroom",
			"item_label": "Cogumelos da Mata",
			"qty": 2,
			"reward_money": 32,
			"reward_subs": 28,
			"prompt": "Quero preparar um refogado caprichado hoje! Traz 2 Cogumelos da Mata que te pago $ 32 e indico seu VibeTube pros pescadores!",
			"thanks": "Isso aí vai ficar um espetáculo na panela! Todo mundo lá da prainha já se inscreveu no teu canal!",
		},
	},
	{
		"id": &"gui",
		"name": "Gui Trilheiro",
		"role": "Ciclista aventureiro",
		"hat_style": &"cap",
		"hat_color": Color(0.92, 0.48, 0.18),
		"prop_kind": &"none",
		"jacket": Color(0.24, 0.50, 0.82),
		"pants": Color(0.22, 0.24, 0.28),
		"boots": Color(0.26, 0.20, 0.16),
		"skin": Color(0.92, 0.78, 0.66),
		"hair": Color(0.34, 0.23, 0.15),
		"tent_primary": Color(0.24, 0.48, 0.80),
		"tent_trim": Color(0.92, 0.52, 0.20),
		"preferred_poi": &"ponte_do_riacho",
		"has_backpack": true,
		"request": {
			"item_id": &"wild_berry",
			"item_label": "Amoras Silvestres",
			"qty": 2,
			"reward_money": 25,
			"reward_subs": 20,
			"prompt": "Pedalei forte hoje e fiquei sem lanche! Me arruma 2 Amoras Silvestres? Pago $ 25 e compartilho seu canal com minha turma de bike!",
			"thanks": "Energia renovada na hora!! Acabei de mandar o link do seu VibeTube no grupo do pedal!",
		},
	},
]

var base_seed: int = DEFAULT_SEED
var fulfilled_request_days: Array[int] = []
var friendships: Dictionary[StringName, int] = {}
var talked_today_day: int = 1
var talked_today_ids: Array[StringName] = []
var last_petted_period_key: String = ""
var pet_following: bool = false
var pet_follow_day: int = 0


func _init(seed_value: int = DEFAULT_SEED) -> void:
	base_seed = maxi(1, seed_value)


static func get_period_for_hour(hour: float) -> Period:
	var h: float = fposmod(hour, 24.0)
	if h >= 6.5 and h < 11.5:
		return Period.MORNING
	if h >= 11.5 and h < 18.0:
		return Period.AFTERNOON
	if h >= 18.0 and h < 22.5:
		return Period.EVENING_FIREPIT
	return Period.NIGHT_TENT


static func get_period_key(day: int, hour: float) -> String:
	var p: Period = get_period_for_hour(hour)
	return "d%d_p%d" % [maxi(1, day), int(p)]


static func get_profile(visitor_id: StringName) -> Dictionary:
	for p: Dictionary in VISITOR_PROFILES:
		if (p["id"] as StringName) == visitor_id:
			return p
	return {}


static func build_appearance(profile: Dictionary) -> AvatarAppearanceData:
	var app := AvatarAppearanceData.new()
	app.outfit_id = profile.get("id", &"visitor") as StringName
	app.jacket_color = profile.get("jacket", app.jacket_color) as Color
	app.pants_color = profile.get("pants", app.pants_color) as Color
	app.boots_color = profile.get("boots", app.boots_color) as Color
	app.skin_color = profile.get("skin", app.skin_color) as Color
	app.hair_color = profile.get("hair", app.hair_color) as Color
	return app


## Sorteia deterministicamente 2 a 3 visitantes para lotes livres (NUNCA escolhe blocked_lot_ids).
func select_visitors_for_day(day: int, blocked_lot_ids: Array[StringName] = []) -> Array[Dictionary]:
	var d: int = maxi(1, day)
	var free_lots: Array[StringName] = []
	for lid: StringName in ALL_LOT_IDS:
		if not blocked_lot_ids.has(lid):
			free_lots.append(lid)
	if free_lots.is_empty():
		return []

	var rng := _make_day_rng(d, 31)
	var camp_ev: StringName = CampingSchedule.get_event_for_day(d)
	var count: int = 3 if (camp_ev == CampingSchedule.GUITAR_NIGHT or camp_ev == CampingSchedule.CANTINA_MARKET) else (2 + (rng.randi() % 2))
	count = mini(count, free_lots.size())

	var pool_indices: Array[int] = []
	for i: int in VISITOR_PROFILES.size():
		pool_indices.append(i)
	_shuffle_int_array(pool_indices, rng)

	# Na Noite do Violão, garante que Leo do Violão (índice 0) está entre os visitantes do dia!
	var chosen_profiles: Array[Dictionary] = []
	if camp_ev == CampingSchedule.GUITAR_NIGHT:
		chosen_profiles.append(VISITOR_PROFILES[0])
	for idx: int in pool_indices:
		if chosen_profiles.size() >= count:
			break
		var prof: Dictionary = VISITOR_PROFILES[idx]
		if not chosen_profiles.has(prof):
			chosen_profiles.append(prof)

	var lot_indices: Array[int] = []
	for i: int in free_lots.size():
		lot_indices.append(i)
	_shuffle_int_array(lot_indices, rng)

	var poi_pool: Array[StringName] = [
		&"ponte_do_riacho",
		&"mirante_da_serra",
		&"poco_da_nascente",
		&"prainha_do_riacho",
	]
	var used_pois: Array[StringName] = []
	var result: Array[Dictionary] = []

	for i: int in chosen_profiles.size():
		var prof: Dictionary = chosen_profiles[i]
		var lot_id: StringName = free_lots[lot_indices[i]]
		var poi: StringName = prof.get("preferred_poi", &"ponte_do_riacho") as StringName
		if used_pois.has(poi):
			for alt_poi: StringName in poi_pool:
				if not used_pois.has(alt_poi):
					poi = alt_poi
					break
		used_pois.append(poi)

		result.append({
			"visitor_id": prof["id"] as StringName,
			"name": String(prof["name"]),
			"role": String(prof["role"]),
			"lot_id": lot_id,
			"afternoon_poi": poi,
			"bench_slot": mini(i, 2), # Estritamente 0..2, reservando sempre o banco 3 para o jogador
			"morning_spot": &"cantina" if i == 0 else (&"redario" if i == 1 else &"lot"),
		})
	return result


## Retorna o mini-pedido espontâneo único do dia vinculado a um visitante ativo.
func get_daily_mini_request(day: int, active_visitors: Array[Dictionary]) -> Dictionary:
	var d: int = maxi(1, day)
	if active_visitors.is_empty():
		return {}
	var rng := _make_day_rng(d, 73)
	var pick_idx: int = rng.randi_range(0, active_visitors.size() - 1)
	var v_entry: Dictionary = active_visitors[pick_idx]
	var vid: StringName = v_entry["visitor_id"] as StringName
	var prof: Dictionary = get_profile(vid)
	if prof.is_empty():
		return {}
	var req: Dictionary = (prof.get("request", {}) as Dictionary).duplicate(true)
	req["day"] = d
	req["visitor_id"] = vid
	req["visitor_name"] = String(prof["name"])
	req["fulfilled"] = is_request_fulfilled(d)
	return req


func is_request_fulfilled(day: int) -> bool:
	return fulfilled_request_days.has(maxi(1, day))


func can_fulfill_daily_request(
	day: int, visitor_id: StringName, active_visitors: Array[Dictionary], inventory: Inventory
) -> bool:
	if inventory == null or is_request_fulfilled(day):
		return false
	var req: Dictionary = get_daily_mini_request(day, active_visitors)
	if req.is_empty() or (req.get("visitor_id", &"") as StringName) != visitor_id:
		return false
	var iid: StringName = req.get("item_id", &"") as StringName
	var qty: int = maxi(1, int(req.get("qty", 1)))
	return inventory.has_item(iid, qty)


func fulfill_daily_request(
	day: int,
	visitor_id: StringName,
	active_visitors: Array[Dictionary],
	inventory: Inventory,
	needs: NeedsSimulator,
	vibetube: VibeTubeSimulator = null
) -> Dictionary:
	if not can_fulfill_daily_request(day, visitor_id, active_visitors, inventory):
		return {"ok": false}
	var req: Dictionary = get_daily_mini_request(day, active_visitors)
	var iid: StringName = req["item_id"] as StringName
	var qty: int = maxi(1, int(req["qty"]))
	if not inventory.remove_item(iid, qty):
		return {"ok": false}

	var d: int = maxi(1, day)
	fulfilled_request_days.append(d)
	friendships[visitor_id] = int(friendships.get(visitor_id, 0)) + 2

	var r_money: int = maxi(0, int(req.get("reward_money", 24)))
	var r_subs: int = clampi(int(req.get("reward_subs", 22)), 15, 40)
	if needs != null:
		needs.add_money(r_money)
	if vibetube != null:
		vibetube.subscribers += r_subs
		vibetube.milestones.sync_subscribers(vibetube.subscribers)

	return {
		"ok": true,
		"reward_money": r_money,
		"reward_subs": r_subs,
		"thanks": String(req.get("thanks", "Obrigado!")),
		"visitor_name": String(req.get("visitor_name", "")),
	}


func build_dialogue_payload(
	visitor_id: StringName,
	lot_label: String,
	day: int,
	hour: float,
	weather_id: StringName,
	subscribers: int,
	inventory: Inventory,
	active_visitors: Array[Dictionary]
) -> Dictionary:
	var prof: Dictionary = get_profile(visitor_id)
	var d: int = maxi(1, day)
	if talked_today_day != d:
		talked_today_day = d
		talked_today_ids.clear()
	if not talked_today_ids.has(visitor_id):
		talked_today_ids.append(visitor_id)
		friendships[visitor_id] = int(friendships.get(visitor_id, 0)) + 1

	var lines: Array[String] = []
	var period: Period = get_period_for_hour(hour)
	var camp_ev: StringName = CampingSchedule.get_event_for_day(d)

	# 1) Fala contextual de clima ou evento especial
	if weather_id == &"rain":
		lines.append(_rain_line(visitor_id))
	elif camp_ev == CampingSchedule.GUITAR_NIGHT and visitor_id == &"leo":
		lines.append("Hoje é Noite do Violão na Fogueira Coletiva! Cola lá pelas 19:30 que o som vai ser especial!")
	elif camp_ev == CampingSchedule.CANTINA_MARKET:
		lines.append("Aproveitei a Feirinha da Cantina hoje — tudo com 20% de desconto ali na recepção!")
	elif camp_ev == CampingSchedule.STARGAZING_NIGHT:
		lines.append("Dizem que hoje tem chuva de estrelas cadentes à noite. Não tira o olho do céu!")
	elif weather_id == &"cloudy":
		lines.append("Essa neblina suave no vale deixa os pinheiros com cara de filme!")
	else:
		lines.append(_period_line(visitor_id, period))

	# 2) Reconhecimento progressivo do canal VibeTube ou itens da mochila
	if subscribers >= 250:
		lines.append("Você já é famoso(a) aqui no Recanto! Todo mundo comenta os seus vídeos do VibeTube!")
	elif subscribers >= 45:
		lines.append("Ei, eu vi o seu vlog do vale ontem! Aquele enquadramento da ponte ficou ótimo!")
	elif visitor_id == &"tonho" and inventory != null:
		if inventory.has_item(&"fishing_rod"):
			lines.append("Opa, bela vara telescópica! O Poço da Nascente e a Prainha estão cheios de peixe hoje.")
		else:
			lines.append("Se curtir pescar, a Cantina vende uma vara boa — e o Pipoca adora um lambari fresco!")
	else:
		lines.append(_character_flavor_line(visitor_id))

	# 3) Mini-pedido espontâneo do dia (se pertencer a este visitante)
	var req: Dictionary = get_daily_mini_request(d, active_visitors)
	var has_req_here: bool = not req.is_empty() and (req.get("visitor_id", &"") as StringName) == visitor_id
	var req_fulfilled: bool = is_request_fulfilled(d)
	var can_deliver: bool = has_req_here and not req_fulfilled and can_fulfill_daily_request(d, visitor_id, active_visitors, inventory)
	var have_qty: int = inventory.get_count(req["item_id"] as StringName) if (has_req_here and inventory != null) else 0

	return {
		"visitor_id": visitor_id,
		"name": String(prof.get("name", String(visitor_id))),
		"role": String(prof.get("role", "Campista")),
		"lot_label": lot_label,
		"lines": lines,
		"has_request": has_req_here,
		"request_fulfilled": req_fulfilled,
		"request_prompt": String(req.get("prompt", "")) if has_req_here else "",
		"request_item_label": String(req.get("item_label", "")) if has_req_here else "",
		"request_qty": int(req.get("qty", 1)) if has_req_here else 0,
		"request_have_qty": have_qty,
		"request_reward_money": int(req.get("reward_money", 0)) if has_req_here else 0,
		"request_reward_subs": int(req.get("reward_subs", 0)) if has_req_here else 0,
		"can_deliver_request": can_deliver,
	}


func can_pet_now(day: int, hour: float) -> bool:
	return get_period_key(day, hour) != last_petted_period_key


func pet_mascot(day: int, hour: float, needs: NeedsSimulator) -> bool:
	if not can_pet_now(day, hour):
		return false
	last_petted_period_key = get_period_key(day, hour)
	if needs != null:
		needs.apply_meal(0.0, PET_COMFORT_GAIN, 0.0)
	return true


func get_available_treat_id(inventory: Inventory) -> StringName:
	if inventory == null:
		return &""
	for tid: StringName in PET_TREAT_ITEMS:
		if inventory.has_item(tid, 1):
			return tid
	return &""


func give_pet_treat(day: int, inventory: Inventory) -> StringName:
	var tid: StringName = get_available_treat_id(inventory)
	if tid.is_empty():
		return &""
	if not inventory.remove_item(tid, 1):
		return &""
	pet_follow_day = maxi(1, day)
	pet_following = true
	return tid


func is_pet_following_on_day(day: int) -> bool:
	return pet_following and pet_follow_day == maxi(1, day)


func stop_pet_following() -> void:
	pet_following = false


func on_day_changed(new_day: int) -> void:
	var d: int = maxi(1, new_day)
	if talked_today_day != d:
		talked_today_day = d
		talked_today_ids.clear()
	if pet_follow_day != d:
		pet_following = false


func to_dict() -> Dictionary[String, Variant]:
	var req_days: Array[int] = []
	for d: int in fulfilled_request_days:
		req_days.append(d)
	var fr_out: Dictionary[String, int] = {}
	for k: StringName in friendships.keys():
		fr_out[String(k)] = int(friendships[k])
	var talked_out: Array[String] = []
	for tid: StringName in talked_today_ids:
		talked_out.append(String(tid))
	var out: Dictionary[String, Variant] = {
		"fulfilled_request_days": req_days,
		"friendships": fr_out,
		"talked_today_day": talked_today_day,
		"talked_today_ids": talked_out,
		"last_petted_period_key": last_petted_period_key,
		"pet_following": pet_following,
		"pet_follow_day": pet_follow_day,
	}
	return out


func from_dict(data: Dictionary) -> void:
	fulfilled_request_days.clear()
	friendships.clear()
	talked_today_ids.clear()
	last_petted_period_key = String(data.get("last_petted_period_key", ""))
	pet_following = bool(data.get("pet_following", false))
	pet_follow_day = maxi(0, int(data.get("pet_follow_day", 0)))
	talked_today_day = maxi(1, int(data.get("talked_today_day", 1)))

	var raw_days: Variant = data.get("fulfilled_request_days", [])
	if raw_days is Array:
		for v: Variant in (raw_days as Array):
			var di: int = int(v)
			if di >= 1 and not fulfilled_request_days.has(di):
				fulfilled_request_days.append(di)

	var raw_fr: Variant = data.get("friendships", {})
	if raw_fr is Dictionary:
		var frd: Dictionary = raw_fr as Dictionary
		for fk: Variant in frd.keys():
			if fk is String:
				friendships[StringName(String(fk))] = maxi(0, int(frd[fk]))

	var raw_talked: Variant = data.get("talked_today_ids", [])
	if raw_talked is Array:
		for tv: Variant in (raw_talked as Array):
			if tv is String and not String(tv).is_empty():
				var sn: StringName = StringName(String(tv))
				if not talked_today_ids.has(sn):
					talked_today_ids.append(sn)


func _rain_line(vid: StringName) -> String:
	match vid:
		&"leo":
			return "Que chuvinha boa pra ficar ouvindo a lona e afinando o violão!"
		&"bia":
			return "Dia chuvoso deixa o vale com cores incríveis pra gravar perto do abrigo!"
		&"marta":
			return "Com essa chuva, um chá quente de ervas na caneca vale ouro."
		&"tonho":
			return "Tempo nublado com chuva fina é quando os peixes ficam mais ativos no lago!"
		_:
			return "Chuva boa! Só cuidado nas curvas da estrada de terra se sair de bike."


func _period_line(vid: StringName, period: Period) -> String:
	match period:
		Period.MORNING:
			return "Bom dia! Nada como acordar com esse ar fresco de pinheiro no camping."
		Period.AFTERNOON:
			match vid:
				&"bia":
					return "A luz da tarde aqui pelo vale tá perfeita pra fazer uns takes pro VibeTube!"
				&"tonho":
					return "Tarde tranquila pra caminhar até a margem e sentir a brisa do riacho."
				_:
					return "Passeando pelas trilhas do Recanto pra esticar as pernas antes do pôr do sol!"
		Period.EVENING_FIREPIT:
			if vid == &"leo":
				return "Puxa um banco aí na fogueira! Sempre cabe mais gente nessa roda."
			return "A Fogueira Coletiva é o coração do camping à noite — bom demais aquecer as mãos aqui!"
		_:
			return "Já está tarde, logo vou me recolher pra minha barraca descansar."


func _character_flavor_line(vid: StringName) -> String:
	match vid:
		&"leo":
			return "Se passar de bicicleta e tocar a campainha, eu sempre dou um alô!"
		&"bia":
			return "Dica de gravação: centraliza bem o ponto cênico no quadro que o público adora!"
		&"marta":
			return "Você já experimentou o Chá de Amoras & Ervas no fogareiro? Recupera o ânimo na hora!"
		&"tonho":
			return "O Pipoca ali na Cantina fica todo faceiro quando ganha um lambari fresco!"
		_:
			return "Adoro ouvir o trim-trim da campainha quando você passa pedalando pela trilha!"


func _make_day_rng(day: int, salt: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = (base_seed * 104729) ^ (day * 2654435761) ^ (salt * 7919)
	var _warmup: int = rng.randi()
	return rng


func _shuffle_int_array(arr: Array[int], rng: RandomNumberGenerator) -> void:
	for i: int in range(arr.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: int = arr[i]
		arr[i] = arr[j]
		arr[j] = tmp
