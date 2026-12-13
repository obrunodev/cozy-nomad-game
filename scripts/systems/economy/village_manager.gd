class_name VillageManager
extends Node
## Coordena serviços do Camping Fase 1 (Recepção/Cantina, Mural de Bicos, Varanda Wi-Fi, Vestiário e Portão).

signal open_station_ui(station_id: StringName)
signal status_message(text: String)
signal refuel_requested()

const OLD_CAR_PRICE: int = 450
const FUEL_PRICE_PER_LITER: float = 2.0

var shop: ShopSystem = ShopSystem.new()
var job_board: JobBoard = JobBoard.new()
var old_car_owned: bool = false

var _world: ValleyWorld = null
var _player: PlayerController = null
var _hud: GameHUD = null
var _lighting: WorldLighting = null
var _journal: NomadJournal = null
var _vibetube: VibeTubeSimulator = null
var _current_day: int = 1
var _job_beacon: MeshInstance3D = null


func _ready() -> void:
	if not Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.connect(_on_time_changed)


func _exit_tree() -> void:
	if Events.time_changed.is_connected(_on_time_changed):
		Events.time_changed.disconnect(_on_time_changed)


func setup(world: ValleyWorld, player: PlayerController, hud: GameHUD = null) -> void:
	_world = world
	_player = player
	_hud = hud
	if _world != null and _world.village != null:
		if not _world.village.station_activated.is_connected(_on_station_activated):
			_world.village.station_activated.connect(_on_station_activated)
		_world.village.set_display_car_sold(old_car_owned)
	_build_job_beacon()


func set_progression_sources(
	journal: NomadJournal, vibetube: VibeTubeSimulator, lighting: WorldLighting = null
) -> void:
	_journal = journal
	_vibetube = vibetube
	_lighting = lighting
	if _lighting != null:
		_current_day = _lighting.day_count


func get_current_day() -> int:
	return _lighting.day_count if _lighting != null else _current_day


func get_shop_price_multiplier() -> float:
	return CampingSchedule.get_price_multiplier(get_current_day())


func get_item_effective_price(item: ItemData) -> int:
	return shop.get_effective_price(item, get_shop_price_multiplier())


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
	var mult: float = get_shop_price_multiplier()
	var cost: int = shop.get_effective_price(item, mult)
	var ok: bool = shop.buy_item(item_id, _player.inventory, _player.needs, mult)
	if ok:
		status_message.emit("Comprou %s (-$ %d)" % [item.display_name, cost])
	else:
		status_message.emit("Sem dinheiro suficiente ou mochila cheia.")
	return ok


func accept_job(job_id: StringName) -> bool:
	var ok: bool = job_board.accept_job(job_id, get_max_vehicle_tier())
	if ok and job_board.active_job != null:
		_update_job_beacon()
		status_message.emit("Bico aceito: %s → vá até %s" % [job_board.active_job.title, job_board.active_job.target_label])
	else:
		status_message.emit("Bico indisponível ou requer veículo melhor.")
	return ok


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
	Events.vehicle_purchased.emit(&"old_car")
	status_message.emit("Parabéns! Você comprou o 1º Carro Velho! Bicos Tier 1 desbloqueados!")
	return true


func set_old_car_owned_from_save(owned: bool) -> void:
	old_car_owned = owned
	if _player != null and owned:
		_player.inventory.set_capacity(24)
	if _world != null and _world.village != null:
		_world.village.set_display_car_sold(owned)


func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var has_net: bool = SignalCoverage.has_signal_at(_player.global_position)
	if _hud != null:
		_hud.set_signal_available(has_net)

	if job_board.active_job != null:
		var reward: int = job_board.try_complete_at_position(_player.global_position, _player.needs)
		if reward > 0:
			_update_job_beacon()
			status_message.emit("Bico concluído! +$ %d recebidos!" % reward)


func _on_station_activated(station_id: StringName, _actor: Node) -> void:
	if station_id == &"wifi_plaza":
		status_message.emit("Varanda Wi-Fi: Sinal Forte! Aperte [Tab] para abrir o VibeTube e publicar vídeos.")
		return
	if station_id == &"bathhouse":
		if _player != null:
			_player.needs.comfort = minf(_player.needs.comfort + 20.0, 100.0)
			_player.needs.energy = minf(_player.needs.energy + 6.0, 100.0)
		status_message.emit("Banho rápido e água fresca na pia coletiva! (+Conforto)")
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


func _build_job_beacon() -> void:
	if _world == null:
		return
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.22
	cyl.bottom_radius = 0.40
	cyl.height = 12.0
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.98, 0.80, 0.28, 0.48)
	mat.emission_enabled = true
	mat.emission = Color(0.98, 0.78, 0.24)
	mat.emission_energy_multiplier = 1.4
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED

	_job_beacon = MeshInstance3D.new()
	_job_beacon.name = "JobTargetBeacon"
	_job_beacon.mesh = cyl
	_job_beacon.material_override = mat
	_job_beacon.visible = false
	_world.add_child(_job_beacon)


func _update_job_beacon() -> void:
	if _job_beacon == null or _world == null:
		return
	if job_board.active_job == null:
		_job_beacon.visible = false
		return
	var p: Vector2 = job_board.active_job.target_pos
	var hy: float = _world.height_at(p.x, p.y)
	_job_beacon.global_position = Vector3(p.x, hy + 6.0, p.y)
	_job_beacon.visible = true
