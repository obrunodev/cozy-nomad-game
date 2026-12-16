class_name VillageManager
extends Node
## Coordena serviços do Camping Fase 1 (Recepção/Cantina, Mural de Bicos, Varanda Wi-Fi, Vestiário, Fogueira e Portão).

signal open_station_ui(station_id: StringName)
signal status_message(text: String)
signal refuel_requested()
signal job_state_changed()

const OLD_CAR_PRICE: int = 450
const BIKE_PANNIER_PRICE: int = 120
const FUEL_PRICE_PER_LITER: float = 2.0

var shop: ShopSystem = ShopSystem.new()
var job_board: JobBoard = JobBoard.new()
var old_car_owned: bool = false
var bike_pannier_owned: bool = false

var _world: ValleyWorld = null
var _player: PlayerController = null
var _hud: GameHUD = null
var _camp: CampManager = null
var _bike: BicycleController = null
var _lighting: WorldLighting = null
var _journal: NomadJournal = null
var _vibetube: VibeTubeSimulator = null
var _clip_capture: ClipCapture = null
var _current_day: int = 1


func _ready() -> void:
	if not Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.connect(_on_time_changed)
	if not Events.clip_captured.is_connected(_on_clip_captured):
		Events.clip_captured.connect(_on_clip_captured)


func _exit_tree() -> void:
	if Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.disconnect(_on_time_changed)
	if Events.clip_captured.is_connected(_on_clip_captured):
		Events.clip_captured.disconnect(_on_clip_captured)


func setup(world: ValleyWorld, player: PlayerController, hud: GameHUD = null) -> void:
	_world = world
	_player = player
	_hud = hud
	if _world != null and _world.village != null:
		if not _world.village.station_activated.is_connected(_on_station_activated):
			_world.village.station_activated.connect(_on_station_activated)
		_world.village.set_display_car_sold(old_car_owned)


func set_progression_sources(
	journal: NomadJournal,
	vibetube: VibeTubeSimulator,
	lighting: WorldLighting = null,
	clip_capture: ClipCapture = null
) -> void:
	_journal = journal
	_vibetube = vibetube
	_lighting = lighting
	_clip_capture = clip_capture
	if _lighting != null:
		_current_day = _lighting.day_count


func bind_camp_and_bike(camp: CampManager, bike: BicycleController) -> void:
	_camp = camp
	_bike = bike


func is_prop_owned(item_id: StringName) -> bool:
	var norm: StringName = CampPropCatalog.normalize_id(item_id)
	if not CampPropCatalog.is_extra_prop(norm):
		return false
	if _player != null and _player.inventory.has_item(norm):
		return true
	return _camp != null and is_instance_valid(_camp) and _camp.has_placed_extra_prop(norm)


func get_item_price_multiplier(item_id: StringName) -> float:
	var mult: float = get_shop_price_multiplier()
	if (
		CampPropCatalog.normalize_id(item_id) == &"camp_lights"
		and _vibetube != null
		and _vibetube.milestones.get_state(&"ms_500") == VibeTubeMilestones.STATE_COMPLETED
	):
		mult *= 0.70
	return mult


func get_current_day() -> int:
	return _lighting.day_count if _lighting != null else _current_day


func get_shop_price_multiplier() -> float:
	return CampingSchedule.get_price_multiplier(get_current_day())


func get_item_effective_price(item: ItemData) -> int:
	if item == null:
		return 0
	return shop.get_effective_price(item, get_item_price_multiplier(item.item_id))


func get_exit_gate_status() -> Dictionary:
	var subs: int = _vibetube.subscribers if _vibetube != null else 0
	var money: int = _player.needs.money if _player != null else 0
	if _journal != null:
		return _journal.evaluate_phase1_goal(subs, money)
	var fallback := NomadJournal.new()
	return fallback.evaluate_phase1_goal(subs, money)


func get_max_vehicle_tier() -> int:
	return 1 if old_car_owned else 0


func buy_shop_item(item_id: StringName) -> bool:
	if _player == null:
		return false
	var item: ItemData = shop.get_item(item_id)
	if item == null:
		return false
	if item.item_id == &"bike_pannier" and bike_pannier_owned:
		status_message.emit("Alforje da bicicleta já adquirido!")
		return false
	if is_prop_owned(item.item_id):
		status_message.emit("%s já está com você ou no acampamento!" % item.display_name)
		return false
	var mult: float = get_item_price_multiplier(item.item_id)
	var cost: int = shop.get_effective_price(item, mult)
	var ok: bool = shop.buy_item(item.item_id, _player.inventory, _player.needs, mult)
	if ok:
		UIAudioBank.play_ui(self, UIAudioBank.get_shop_buy_stream(), -6.0)
		if item.item_id == &"bike_pannier":
			bike_pannier_owned = true
			if _bike != null and is_instance_valid(_bike):
				_bike.set_pannier_equipped(true)
			Events.bike_upgrade_purchased.emit(&"bike_pannier")
			status_message.emit("Alforje da Bike instalado! Mochila 24 slots (-$ %d)" % cost)
		else:
			status_message.emit("Comprou %s (-$ %d)" % [item.display_name, cost])
	else:
		status_message.emit("Sem dinheiro suficiente ou mochila cheia.")
	return ok


func sell_shop_item(item_id: StringName, qty: int = 1) -> bool:
	if _player == null:
		return false
	var item: ItemData = shop.get_item(item_id)
	var unit_price: int = shop.get_sell_price(item_id)
	if item == null or unit_price <= 0:
		return false
	var ok: bool = shop.sell_item(item_id, _player.inventory, _player.needs, qty)
	if ok:
		UIAudioBank.play_ui(self, UIAudioBank.get_shop_sell_stream(), -6.0)
		status_message.emit("Vendeu %dx %s (+$ %d)" % [qty, item.display_name, unit_price * qty])
	else:
		status_message.emit("Sem quantidade suficiente na mochila.")
	return ok


func accept_job(job_id: StringName) -> bool:
	var ok: bool = job_board.accept_job(job_id, get_max_vehicle_tier())
	if ok and job_board.active_job != null:
		job_state_changed.emit()
		status_message.emit("Bico aceito: %s → %s" % [job_board.active_job.title, job_board.active_job.target_label])
	else:
		status_message.emit("Bico indisponível ou requer veículo melhor.")
	return ok


func cancel_active_job() -> void:
	if job_board.active_job == null:
		return
	job_board.cancel_active_job()
	job_state_changed.emit()
	status_message.emit("Bico cancelado.")


func notify_job_completed(reward: int, prefix_msg: String = "") -> void:
	job_state_changed.emit()
	var msg: String = (
		"%s Bico concluído! +$ %d recebidos!" % [prefix_msg, reward]
		if not prefix_msg.is_empty()
		else "Bico concluído! +$ %d recebidos!" % reward
	)
	status_message.emit(msg)


func check_photo_job_for_clip(clip: ClipData) -> bool:
	if clip == null or _player == null or job_board.active_job == null:
		return false
	if job_board.active_job.kind != JobData.JobKind.PHOTO:
		return false
	if job_board.active_job.job_id == &"job_lake_photo" and clip.scenic_spot_id == &"poco_da_nascente":
		var reward: int = job_board.complete_active_job(_player.needs)
		if reward > 0:
			notify_job_completed(reward, "Foto do Poço da Nascente capturada!")
			return true
	return false


func try_buy_old_car() -> bool:
	if _player == null or old_car_owned:
		return false
	if not _player.needs.try_spend_money(OLD_CAR_PRICE):
		status_message.emit("Falta dinheiro! Você precisa de $ %d para o 1º Carro Velho." % OLD_CAR_PRICE)
		return false
	old_car_owned = true
	_player.inventory.set_capacity(24)
	if _world != null and _world.village != null:
		_world.village.set_display_car_sold(true)
	UIAudioBank.play_ui(self, UIAudioBank.get_car_fanfare_stream(), -4.5)
	Events.vehicle_purchased.emit(&"old_car")
	status_message.emit("Parabéns! Você comprou o 1º Carro Velho! Bicos Tier 1 desbloqueados!")
	return true


func set_old_car_owned_from_save(owned: bool) -> void:
	old_car_owned = owned
	if _player != null and owned:
		_player.inventory.set_capacity(maxi(24, _player.inventory.max_units))
	if _world != null and _world.village != null:
		_world.village.set_display_car_sold(owned)


func set_bike_pannier_owned_from_save(owned: bool) -> void:
	bike_pannier_owned = owned
	if _player != null and owned:
		_player.inventory.set_capacity(maxi(24, _player.inventory.max_units))
	if _bike != null and is_instance_valid(_bike):
		_bike.set_pannier_equipped(owned)


func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var has_net: bool = SignalCoverage.has_signal_at(_player.global_position)
	if _hud != null:
		_hud.set_signal_available(has_net)

	# Bicos sem ação física exclusiva (ex.: Antena do Mirante Tier 1 com carro) concluem ao chegar no ponto
	if job_board.active_job != null and not job_board.active_job.requires_physical_action:
		var reward: int = job_board.try_complete_at_position(_player.global_position, _player.needs)
		if reward > 0:
			notify_job_completed(reward)


func _on_station_activated(station_id: StringName, _actor: Node) -> void:
	if station_id == &"wifi_plaza":
		status_message.emit("Varanda Wi-Fi: Sinal Forte! Aperte [Tab] para abrir o VibeTube e publicar vídeos.")
		return
	if station_id == &"bathhouse":
		if _player != null:
			_player.needs.comfort = minf(_player.needs.comfort + 20.0, 100.0)
			_player.needs.energy = minf(_player.needs.energy + 6.0, 100.0)
		status_message.emit("Banho rápido na pia coletiva (+Conforto) · Espelho aberto!")
		open_station_ui.emit(&"bathhouse")
		return
	if station_id == &"exit_gate":
		var gate_status: Dictionary = get_exit_gate_status()
		if bool(gate_status.get("completed", false)) and _journal != null:
			if _journal.record_milestone(NomadJournal.PHASE1_GOAL_MILESTONE_ID):
				Events.journal_entry_unlocked.emit(
					&"milestone",
					NomadJournal.PHASE1_GOAL_MILESTONE_ID,
					"Pronto para a Estrada!"
				)
		open_station_ui.emit(&"exit_gate")
		return
	if station_id == &"fuel_pump":
		refuel_requested.emit()
	open_station_ui.emit(station_id)


func _on_time_changed(day: int, _hour: float) -> void:
	_current_day = maxi(1, day)


func _on_clip_captured(clip_id: StringName, _score: float) -> void:
	if _clip_capture == null or _clip_capture.simulator == null:
		return
	var all_clips: Array[ClipData] = _clip_capture.simulator.clips
	for idx: int in range(all_clips.size() - 1, -1, -1):
		if all_clips[idx].clip_id == clip_id:
			check_photo_job_for_clip(all_clips[idx])
			return
