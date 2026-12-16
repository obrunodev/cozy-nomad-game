class_name GameSession
extends Node
## Orquestra uma sessão completa do Cozy Nomad (mundo, jogador, bike, 1º carro, acampamento, clima, vilarejo, VibeTube e save).

const VALLEY_WORLD_SCENE: PackedScene = preload("res://scenes/world/valley_world.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BICYCLE_SCENE: PackedScene = preload("res://scenes/vehicles/bicycle.tscn")
const OLD_CAR_SCENE: PackedScene = preload("res://scenes/vehicles/old_car.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/game_hud.tscn")
const CAMP_UI_SCENE: PackedScene = preload("res://scenes/ui/camp_ui.tscn")
const VILLAGE_UI_SCENE: PackedScene = preload("res://scenes/ui/village_ui.tscn")
const VIBETUBE_UI_SCENE: PackedScene = preload("res://scenes/ui/vibetube_ui.tscn")
const PAUSE_MENU_UI_SCENE: PackedScene = preload("res://scenes/ui/pause_menu_ui.tscn")

var world: ValleyWorld = null
var player: PlayerController = null
var bike: BicycleController = null
var old_car: VehicleController = null
var camp_manager: CampManager = null
var lighting: WorldLighting = null
var weather: WeatherSystem = null
var ambience: AmbienceDirector = null
var atmosphere_juice: AtmosphereJuice = null
var music_stinger: CozyMusicStinger = null
var village_manager: VillageManager = null
var forage_manager: ForageManager = null
var job_props: JobPropsController = null
var fishing_controller: FishingController = null
var visitor_manager: VisitorCampManager = null
var clip_capture: ClipCapture = null
var journal: NomadJournal = NomadJournal.new()

var hud: GameHUD = null
var fishing_hud: FishingHUD = null
var camp_ui: CampUI = null
var village_ui: VillageUI = null
var vibetube_ui: VibeTubeUI = null
var wardrobe_ui: WardrobeUI = null
var pause_menu_ui: PauseMenuUI = null

var _initialized: bool = false
var _last_announced_day: int = 1
var _spot_check_accum: float = 0.0
var _journal_sfx_player: AudioStreamPlayer = null


func _exit_tree() -> void:
	if Events.vehicle_purchased.is_connected(_on_vehicle_purchased):
		Events.vehicle_purchased.disconnect(_on_vehicle_purchased)
	if Events.clip_captured.is_connected(_on_clip_captured_journal):
		Events.clip_captured.disconnect(_on_clip_captured_journal)
	if Events.rare_night_event_triggered.is_connected(_on_rare_night_event_journal):
		Events.rare_night_event_triggered.disconnect(_on_rare_night_event_journal)
	if Events.journal_entry_unlocked.is_connected(_on_journal_entry_unlocked):
		Events.journal_entry_unlocked.disconnect(_on_journal_entry_unlocked)
	if Events.video_published.is_connected(_on_video_published_rewards):
		Events.video_published.disconnect(_on_video_published_rewards)
	if Events.vibetube_milestone_completed.is_connected(_on_vibetube_milestone_completed):
		Events.vibetube_milestone_completed.disconnect(_on_vibetube_milestone_completed)


func build_session(load_existing_save: bool = false, save_path: String = SaveSystem.DEFAULT_SAVE_PATH) -> void:
	if _initialized:
		return
	_initialized = true

	world = VALLEY_WORLD_SCENE.instantiate() as ValleyWorld
	add_child(world)

	player = PLAYER_SCENE.instantiate() as PlayerController
	add_child(player)
	player.setup(world.get_surface_mask())
	var sx: float = -12.0
	var sz: float = 62.0
	player.teleport_to(Vector3(sx, world.height_at(sx, sz) + 0.08, sz), deg_to_rad(28.0))
	player.activate_camera()

	bike = BICYCLE_SCENE.instantiate() as BicycleController
	add_child(bike)
	var bx: float = -6.8
	var bz: float = 62.0
	bike.global_position = Vector3(bx, world.height_at(bx, bz) + 0.05, bz)
	bike.global_rotation = Vector3(0.0, deg_to_rad(90.0), 0.0)
	bike.reset_physics_interpolation()

	hud = HUD_SCENE.instantiate() as GameHUD
	add_child(hud)
	hud.setup(player)

	camp_manager = CampManager.new()
	camp_manager.name = "CampManager"
	add_child(camp_manager)
	camp_manager.setup(world, player)
	hud.bind_camp_manager(camp_manager)

	camp_ui = CAMP_UI_SCENE.instantiate() as CampUI
	add_child(camp_ui)
	camp_ui.setup(camp_manager, player, hud)

	lighting = WorldLighting.new()
	lighting.name = "WorldLighting"
	add_child(lighting)
	lighting.setup(world.world_environment, world.sun_light)
	camp_manager.sleep_completed.connect(lighting.set_time)

	weather = WeatherSystem.new()
	weather.name = "WeatherSystem"
	add_child(weather)
	weather.setup(lighting, player, player)
	hud.set_forecast(weather.forecast)

	ambience = AmbienceDirector.new()
	ambience.name = "AmbienceDirector"
	add_child(ambience)
	ambience.setup(world.layout, world.get_surface_mask(), lighting, weather, player)

	if world.wildlife != null:
		world.wildlife.bind_player(player)

	atmosphere_juice = AtmosphereJuice.new()
	atmosphere_juice.name = "AtmosphereJuice"
	add_child(atmosphere_juice)
	atmosphere_juice.setup(world, player, camp_manager, lighting, weather)

	village_manager = VillageManager.new()
	village_manager.name = "VillageManager"
	add_child(village_manager)
	village_manager.setup(world, player, hud)
	village_manager.bind_camp_and_bike(camp_manager, bike)
	camp_ui.bind_village_manager(village_manager)

	wardrobe_ui = WardrobeUI.new()
	wardrobe_ui.name = "WardrobeUI"
	add_child(wardrobe_ui)
	wardrobe_ui.setup(player, village_manager, camp_manager, hud)

	village_ui = VILLAGE_UI_SCENE.instantiate() as VillageUI
	add_child(village_ui)
	village_ui.setup(village_manager, player, hud, Callable(self, "_refuel_old_car"), wardrobe_ui)

	forage_manager = ForageManager.new()
	forage_manager.name = "ForageManager"
	add_child(forage_manager)
	forage_manager.setup(world, player, weather, hud, lighting.day_count)

	job_props = JobPropsController.new()
	job_props.name = "JobPropsController"
	add_child(job_props)
	job_props.setup(world, player, bike, village_manager, lighting, hud)

	clip_capture = ClipCapture.new()
	clip_capture.name = "ClipCapture"
	add_child(clip_capture)
	clip_capture.setup(world, player, camp_manager, lighting, weather, ambience, atmosphere_juice)
	camp_manager.bind_tripod_dependencies(clip_capture, lighting, weather, hud)
	camp_manager.sleep_completed.connect(_on_day_slept_vibetube)
	camp_manager.sleep_completed.connect(_on_sleep_completed_progression)
	camp_manager.recipe_cooked_detailed.connect(_on_recipe_cooked_journal)

	music_stinger = CozyMusicStinger.new()
	music_stinger.name = "CozyMusicStinger"
	add_child(music_stinger)
	music_stinger.setup(world, player, camp_manager, lighting, clip_capture)
	player.relax_hour_requested.connect(_on_player_relax_hour)

	fishing_hud = FishingHUD.new()
	fishing_hud.name = "FishingHUD"
	add_child(fishing_hud)

	fishing_controller = FishingController.new()
	fishing_controller.name = "FishingController"
	add_child(fishing_controller)
	fishing_controller.setup(world, player, lighting, weather, journal, clip_capture, fishing_hud, hud)

	village_manager.set_progression_sources(journal, clip_capture.simulator, lighting, clip_capture)

	visitor_manager = VisitorCampManager.new()
	visitor_manager.name = "VisitorCampManager"
	add_child(visitor_manager)
	visitor_manager.setup(world, player, camp_manager, lighting, weather, clip_capture, hud)

	vibetube_ui = VIBETUBE_UI_SCENE.instantiate() as VibeTubeUI
	add_child(vibetube_ui)
	vibetube_ui.setup(clip_capture, player, hud, lighting, journal, weather.forecast, camp_manager)

	pause_menu_ui = PAUSE_MENU_UI_SCENE.instantiate() as PauseMenuUI
	add_child(pause_menu_ui)
	pause_menu_ui.setup(
		player,
		camp_manager,
		vibetube_ui,
		hud,
		Callable(self, "_save_interactive"),
		Callable(self, "_load_interactive")
	)

	_build_journal_sfx()
	Events.vehicle_purchased.connect(_on_vehicle_purchased)
	Events.clip_captured.connect(_on_clip_captured_journal)
	Events.rare_night_event_triggered.connect(_on_rare_night_event_journal)
	Events.journal_entry_unlocked.connect(_on_journal_entry_unlocked)
	Events.video_published.connect(_on_video_published_rewards)
	Events.vibetube_milestone_completed.connect(_on_vibetube_milestone_completed)
	_last_announced_day = lighting.day_count

	if load_existing_save and FileAccess.file_exists(save_path):
		var data: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
		apply_saved_state(data)


func _process(delta: float) -> void:
	if hud != null:
		var fuel_pct: float = old_car.fuel.ratio() * 100.0 if (old_car != null and is_instance_valid(old_car)) else -1.0
		var job_txt: String = village_manager.job_board.get_hud_status_text() if village_manager != null else ""
		hud.set_extra_status(fuel_pct, job_txt)
		hud.set_active_buffs(player.needs.buffs.get_active_labels() if player != null else [])

	if lighting != null and lighting.day_count > _last_announced_day and lighting.hour >= 6.0:
		_last_announced_day = lighting.day_count
		var ev_id: StringName = CampingSchedule.get_event_for_day(_last_announced_day)
		Events.day_started.emit(_last_announced_day, ev_id)
		_on_day_slept_vibetube(_last_announced_day, lighting.hour)

	_spot_check_accum += delta
	if _spot_check_accum >= 0.4:
		_spot_check_accum = 0.0
		_check_scenic_spot_discovery()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var kev: InputEventKey = event as InputEventKey
		if kev.pressed and not kev.echo:
			if kev.physical_keycode == KEY_F5:
				_save_interactive()
			elif kev.physical_keycode == KEY_F9:
				_load_interactive()
			elif kev.physical_keycode == KEY_R and old_car != null and is_instance_valid(old_car):
				if player.current_state == PlayerController.PlayerState.ON_FOOT and not player.has_open_ui_menu():
					if camp_manager == null or camp_manager.placing_kind.is_empty():
						if player.global_position.distance_to(old_car.global_position) <= 4.0:
							old_car.request_sleep_inside(player)


func spawn_old_car(pos: Vector3 = Vector3.ZERO, yaw: float = -PI * 0.5) -> VehicleController:
	if old_car != null and is_instance_valid(old_car):
		return old_car
	old_car = OLD_CAR_SCENE.instantiate() as VehicleController
	old_car.name = "OldCar"
	add_child(old_car)
	var spawn_p: Vector3 = pos
	if spawn_p == Vector3.ZERO:
		spawn_p = Vector3(-10.0, ValleyLayout.VILLAGE_Y + 0.08, 66.0)
	old_car.teleport_vehicle(spawn_p, yaw)
	old_car.sleep_requested.connect(_on_car_sleep_requested)
	return old_car


func sync_announced_day(day: int) -> void:
	_last_announced_day = day


func save_session(path: String = SaveSystem.DEFAULT_SAVE_PATH) -> Error:
	return SaveSystem.save_game(serialize_session(), path)


func serialize_session() -> Dictionary[String, Variant]:
	return SessionPersistenceHelper.serialize(self)


func apply_saved_state(state: Dictionary[String, Variant]) -> void:
	SessionPersistenceHelper.apply(self, state)


func _on_player_relax_hour(_spot: RelaxSpot) -> void:
	if lighting != null:
		var next_h: float = lighting.hour + 1.0
		var next_d: int = lighting.day_count
		if next_h >= 24.0:
			next_h -= 24.0
			next_d += 1
		lighting.set_time(next_d, next_h)
		if weather != null:
			weather.sync_to_forecast(false)
	if hud != null:
		hud.show_toast("Você relaxou por 1 hora (+Energia, +Conforto)", 2.8)


func _on_vehicle_purchased(vehicle_id: StringName) -> void:
	if vehicle_id == &"old_car":
		spawn_old_car()


func _on_car_sleep_requested(car: VehicleController, _actor: Node) -> void:
	camp_manager.enter_car_shelter(car, car.inside_anchor)
	camp_ui.open_shelter_menu()


func _on_day_slept_vibetube(new_day: int, _wake_hour: float) -> void:
	var paid: int = clip_capture.simulator.process_daily_payout(player.needs, new_day)
	if hud != null:
		hud.set_morning_badge(clip_capture.simulator.has_unseen_morning_summary())
	if paid > 0 and hud != null:
		hud.show_toast("VibeTube creditou +$ %d hoje!" % paid, 3.5)


func _on_video_published_rewards(_video_id: StringName) -> void:
	if clip_capture == null or player == null or village_manager == null:
		return
	clip_capture.simulator.deliver_pending_rewards(
		player.inventory, village_manager.shop, Callable(player, "unlock_cosmetic")
	)


func _on_vibetube_milestone_completed(_milestone_id: StringName, reward_money: int, _reward_item_id: StringName) -> void:
	if hud != null:
		hud.show_toast("★ Marco VibeTube concluído! (+$ %d e recebido!)" % reward_money, 4.0)


func _on_sleep_completed_progression(new_day: int, _wake_hour: float) -> void:
	if weather != null:
		weather.sync_to_forecast(true)
	journal.record_night_slept()

	var sleep_pos: Vector3 = player.global_position
	if camp_manager.current_shelter != null and is_instance_valid(camp_manager.current_shelter):
		sleep_pos = camp_manager.current_shelter.global_position
	elif camp_manager.active_tent != null and is_instance_valid(camp_manager.active_tent):
		sleep_pos = camp_manager.active_tent.global_position

	if world != null and world.layout != null:
		var lot: Dictionary = world.layout.get_camp_lot_at(sleep_pos.x, sleep_pos.z)
		if not lot.is_empty():
			var lot_id: StringName = lot["id"] as StringName
			var lot_name: String = String(lot.get("name", NomadJournal.get_lot_name(lot_id)))
			if journal.record_lot_slept(lot_id):
				Events.journal_entry_unlocked.emit(&"lot", lot_id, lot_name)

	_last_announced_day = new_day
	var ev_id: StringName = CampingSchedule.get_event_for_day(new_day)
	Events.day_started.emit(new_day, ev_id)
	if not ev_id.is_empty() and hud != null:
		hud.show_toast("Dia %d: %s!" % [new_day, CampingSchedule.get_event_title(ev_id)], 3.8)


func _on_clip_captured_journal(clip_id: StringName, _score: float) -> void:
	if clip_capture == null:
		return
	var found_clip: ClipData = null
	var all_clips: Array[ClipData] = clip_capture.simulator.clips
	for idx: int in range(all_clips.size() - 1, -1, -1):
		if all_clips[idx].clip_id == clip_id:
			found_clip = all_clips[idx]
			break
	if found_clip == null:
		return

	if not found_clip.scenic_spot_id.is_empty():
		var sid: StringName = found_clip.scenic_spot_id
		var sname: String = NomadJournal.get_scenic_spot_name(sid)
		if journal.discover_spot(sid):
			Events.journal_entry_unlocked.emit(&"scenic_discovery", sid, sname)

		var is_night: bool = found_clip.tags.has(&"night_vibe") or (lighting != null and lighting.is_night())
		var is_rain: bool = found_clip.tags.has(&"rain") or (weather != null and weather.current_weather == WeatherSystem.WeatherKind.RAIN)
		var is_clear: bool = (not is_night) and (not is_rain) and (weather == null or weather.current_weather == WeatherSystem.WeatherKind.CLEAR)

		if is_clear and journal.record_spot_condition(sid, &"clear"):
			Events.journal_entry_unlocked.emit(&"scenic_condition", sid, "%s (Sol)" % sname)
		if is_rain and journal.record_spot_condition(sid, &"rain"):
			Events.journal_entry_unlocked.emit(&"scenic_condition", sid, "%s (Chuva)" % sname)
		if is_night and journal.record_spot_condition(sid, &"night"):
			Events.journal_entry_unlocked.emit(&"scenic_condition", sid, "%s (Noite)" % sname)

	for sound_id: StringName in NomadJournal.NIGHT_SOUND_IDS:
		if found_clip.tags.has(sound_id) and journal.record_night_sound(sound_id):
			Events.journal_entry_unlocked.emit(&"night_sound", sound_id, NomadJournal.get_night_sound_name(sound_id))


func _on_rare_night_event_journal(event_id: StringName, _world_pos: Vector3) -> void:
	if player == null or camp_manager == null:
		return
	var in_shelter: bool = (
		player.current_state == PlayerController.PlayerState.CAMP_SHELTER
		or camp_manager.current_shelter != null
		or camp_manager.listening_in_shelter
	)
	if in_shelter and journal.record_night_sound(event_id):
		Events.journal_entry_unlocked.emit(&"night_sound", event_id, NomadJournal.get_night_sound_name(event_id))


func _on_recipe_cooked_journal(recipe_id: StringName, perfect: bool = false) -> void:
	if journal.record_recipe_cooked(recipe_id, perfect):
		Events.journal_entry_unlocked.emit(&"recipe", recipe_id, NomadJournal.get_recipe_name(recipe_id))
	if perfect and clip_capture != null:
		clip_capture.mark_perfect_cook_window(recipe_id, ClipCapture.PERFECT_COOK_WINDOW_SEC)


func _on_journal_entry_unlocked(_category: StringName, _entry_id: StringName, display_name: String) -> void:
	if hud != null:
		hud.show_toast("✦ Novo selo no Diário: %s!" % display_name, 3.6)
	if _journal_sfx_player != null:
		_journal_sfx_player.play()


func _check_scenic_spot_discovery() -> void:
	if world == null or player == null or not is_instance_valid(player):
		return
	var pos: Vector3 = player.global_position
	for spot: ScenicSpot in world.scenic_nodes:
		if pos.distance_to(spot.global_position) <= spot.spot_radius:
			if journal.discover_spot(spot.spot_id):
				Events.journal_entry_unlocked.emit(&"scenic_discovery", spot.spot_id, spot.display_name)


func _build_journal_sfx() -> void:
	_journal_sfx_player = AudioStreamPlayer.new()
	_journal_sfx_player.name = "JournalUnlockSFX"
	_journal_sfx_player.bus = &"UI"
	_journal_sfx_player.stream = ProceduralAudioBank.get_journal_chime_stream()
	_journal_sfx_player.volume_db = -4.0
	add_child(_journal_sfx_player)


func _save_interactive() -> void:
	save_session(SaveSystem.DEFAULT_SAVE_PATH)
	if hud != null:
		hud.show_toast("Jogo salvo!", 2.5)


func _load_interactive() -> void:
	if FileAccess.file_exists(SaveSystem.DEFAULT_SAVE_PATH):
		apply_saved_state(SaveSystem.load_game(SaveSystem.DEFAULT_SAVE_PATH))
		if hud != null:
			hud.show_toast("Save carregado!", 2.5)


func _refuel_old_car() -> void:
	if old_car == null or not is_instance_valid(old_car):
		return
	var cost: int = old_car.fuel.cost_to_fill(VillageManager.FUEL_PRICE_PER_LITER)
	if cost <= 0:
		if hud != null:
			hud.show_toast("O tanque já está cheio!", 2.5)
		return
	if player.needs.try_spend_money(cost):
		old_car.fuel.refuel_full()
		if hud != null:
			hud.show_toast("Tanque cheio! (-$ %d)" % cost, 3.0)
	elif hud != null:
		hud.show_toast("Saldo insuficiente para encher o tanque ($ %d)." % cost, 3.0)
