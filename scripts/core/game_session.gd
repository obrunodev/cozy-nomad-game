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
var village_manager: VillageManager = null
var clip_capture: ClipCapture = null

var hud: GameHUD = null
var camp_ui: CampUI = null
var village_ui: VillageUI = null
var vibetube_ui: VibeTubeUI = null
var pause_menu_ui: PauseMenuUI = null

var _initialized: bool = false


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

	ambience = AmbienceDirector.new()
	ambience.name = "AmbienceDirector"
	add_child(ambience)
	ambience.setup(world.layout, world.get_surface_mask(), lighting, weather, player)

	village_manager = VillageManager.new()
	village_manager.name = "VillageManager"
	add_child(village_manager)
	village_manager.setup(world, player, hud)

	village_ui = VILLAGE_UI_SCENE.instantiate() as VillageUI
	add_child(village_ui)
	village_ui.setup(village_manager, player, hud, Callable(self, "_refuel_old_car"))

	clip_capture = ClipCapture.new()
	clip_capture.name = "ClipCapture"
	add_child(clip_capture)
	clip_capture.setup(world, player, camp_manager, lighting, weather, ambience)
	camp_manager.sleep_completed.connect(_on_day_slept_vibetube)

	vibetube_ui = VIBETUBE_UI_SCENE.instantiate() as VibeTubeUI
	add_child(vibetube_ui)
	vibetube_ui.setup(clip_capture, player, hud, lighting)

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

	Events.vehicle_purchased.connect(_on_vehicle_purchased)

	if load_existing_save and FileAccess.file_exists(save_path):
		var data: Dictionary[String, Variant] = SaveSystem.load_game(save_path)
		apply_saved_state(data)


func _process(_delta: float) -> void:
	if hud == null:
		return
	var fuel_pct: float = old_car.fuel.ratio() * 100.0 if (old_car != null and is_instance_valid(old_car)) else -1.0
	var job_txt: String = ""
	if village_manager != null and village_manager.job_board.active_job != null:
		var j: JobData = village_manager.job_board.active_job
		job_txt = "%s (%s)" % [j.title, j.target_label]
	hud.set_extra_status(fuel_pct, job_txt)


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


func save_session(path: String = SaveSystem.DEFAULT_SAVE_PATH) -> Error:
	return SaveSystem.save_game(serialize_session(), path)


func serialize_session() -> Dictionary[String, Variant]:
	var owned_vehicles: Array[String] = ["bicycle"]
	if village_manager.old_car_owned:
		owned_vehicles.append("old_car")

	var car_pos: Array[float] = [-10.0, ValleyLayout.VILLAGE_Y + 0.08, 66.0]
	var car_yaw: float = -PI * 0.5
	var car_fuel: float = 0.0
	if old_car != null and is_instance_valid(old_car):
		car_pos = [old_car.global_position.x, old_car.global_position.y, old_car.global_position.z]
		car_yaw = old_car.global_rotation.y
		car_fuel = old_car.fuel.fuel_liters

	var camp_dict: Dictionary[String, Variant] = {}
	if camp_manager.active_tent != null and is_instance_valid(camp_manager.active_tent):
		var tp: Vector3 = camp_manager.active_tent.global_position
		camp_dict["tent"] = {
			"pos": [tp.x, tp.z],
			"yaw": camp_manager.active_tent.global_rotation.y,
			"tier": camp_manager.active_tent.tent_tier,
		}
	if camp_manager.active_stove != null and is_instance_valid(camp_manager.active_stove):
		var sp: Vector3 = camp_manager.active_stove.global_position
		camp_dict["stove"] = {"pos": [sp.x, sp.z], "yaw": camp_manager.active_stove.global_rotation.y}

	var state: Dictionary[String, Variant] = {
		"version": SaveSystem.SCHEMA_VERSION,
		"day": lighting.day_count,
		"hour": lighting.hour,
		"weather": String(weather.get_weather_id()),
		"money": player.needs.money,
		"needs": {
			"hunger": player.needs.hunger,
			"energy": player.needs.energy,
			"comfort": player.needs.comfort,
		},
		"player": {
			"position": [player.global_position.x, player.global_position.y, player.global_position.z],
			"yaw": player.get_aim_yaw(),
			"state": "ON_FOOT",
		},
		"bicycle": {
			"position": [bike.global_position.x, bike.global_position.y, bike.global_position.z],
			"yaw": bike.global_rotation.y,
		},
		"vehicles": {
			"owned": owned_vehicles,
			"active": "old_car" if village_manager.old_car_owned else "bicycle",
			"fuel": car_fuel,
			"car_position": car_pos,
			"car_yaw": car_yaw,
		},
		"inventory": player.inventory.to_dict(),
		"camp": camp_dict,
		"jobs": village_manager.job_board.to_dict(),
		"vibetube": clip_capture.simulator.to_dict(),
	}
	return state


func apply_saved_state(state: Dictionary[String, Variant]) -> void:
	lighting.set_time(int(state.get("day", 1)), float(state.get("hour", 8.0)))
	weather.set_weather_by_id(StringName(String(state.get("weather", "clear"))), true)

	var raw_needs: Variant = state.get("needs", {})
	if raw_needs is Dictionary:
		player.needs.from_dict(raw_needs as Dictionary)
	player.needs.money = maxi(0, int(state.get("money", player.needs.money)))

	var raw_inv: Variant = state.get("inventory", {})
	if raw_inv is Dictionary and not (raw_inv as Dictionary).is_empty():
		player.inventory.from_dict(raw_inv as Dictionary)

	var raw_player: Variant = state.get("player", {})
	if raw_player is Dictionary:
		var pd: Dictionary = raw_player as Dictionary
		var p_arr: Array = pd.get("position", [player.global_position.x, player.global_position.y, player.global_position.z])
		if p_arr.size() >= 3:
			player.teleport_to(Vector3(float(p_arr[0]), float(p_arr[1]), float(p_arr[2])), float(pd.get("yaw", 0.0)))

	var raw_bike: Variant = state.get("bicycle", {})
	if raw_bike is Dictionary and bike != null:
		var bd: Dictionary = raw_bike as Dictionary
		var b_arr: Array = bd.get("position", [])
		if b_arr.size() >= 3:
			bike.global_position = Vector3(float(b_arr[0]), float(b_arr[1]), float(b_arr[2]))
			bike.global_rotation = Vector3(0.0, float(bd.get("yaw", 0.0)), 0.0)
			bike.reset_physics_interpolation()

	var raw_veh: Variant = state.get("vehicles", {})
	if raw_veh is Dictionary:
		var vd: Dictionary = raw_veh as Dictionary
		var owned_arr: Array = vd.get("owned", [])
		var has_car: bool = owned_arr.has("old_car")
		village_manager.set_old_car_owned_from_save(has_car)
		if has_car:
			var cp_arr: Array = vd.get("car_position", [-10.0, ValleyLayout.VILLAGE_Y + 0.08, 66.0])
			var cpos := Vector3(float(cp_arr[0]), float(cp_arr[1]), float(cp_arr[2])) if cp_arr.size() >= 3 else Vector3(-10.0, ValleyLayout.VILLAGE_Y + 0.08, 66.0)
			var car: VehicleController = spawn_old_car(cpos, float(vd.get("car_yaw", -PI * 0.5)))
			car.fuel.fuel_liters = clampf(float(vd.get("fuel", car.fuel.capacity_liters)), 0.0, car.fuel.capacity_liters)

	var raw_jobs: Variant = state.get("jobs", {})
	if raw_jobs is Dictionary:
		village_manager.job_board.from_dict(raw_jobs as Dictionary)

	var raw_vt: Variant = state.get("vibetube", {})
	if raw_vt is Dictionary:
		clip_capture.simulator.from_dict(raw_vt as Dictionary)

	var raw_camp: Variant = state.get("camp", {})
	if raw_camp is Dictionary:
		var cd: Dictionary = raw_camp as Dictionary
		if cd.has("tent") and cd["tent"] is Dictionary:
			var td: Dictionary = cd["tent"] as Dictionary
			var tpos: Array = td.get("pos", [])
			var t_tier: int = int(td.get("tier", 0))
			if tpos.size() >= 2 and camp_manager.active_tent == null:
				player.inventory.add_item(&"tent_igloo" if t_tier >= 1 else &"tent", 1)
				camp_manager.place_at(&"tent", Vector2(float(tpos[0]), float(tpos[1])), float(td.get("yaw", 0.0)))
		if cd.has("stove") and cd["stove"] is Dictionary:
			var sd: Dictionary = cd["stove"] as Dictionary
			var spos: Array = sd.get("pos", [])
			if spos.size() >= 2 and camp_manager.active_stove == null:
				player.inventory.add_item(&"camp_stove", 1)
				camp_manager.place_at(&"camp_stove", Vector2(float(spos[0]), float(spos[1])), float(sd.get("yaw", 0.0)))


func _on_vehicle_purchased(vehicle_id: StringName) -> void:
	if vehicle_id == &"old_car":
		spawn_old_car()


func _on_car_sleep_requested(car: VehicleController, _actor: Node) -> void:
	camp_manager.enter_car_shelter(car, car.inside_anchor)
	camp_ui.open_shelter_menu()


func _on_day_slept_vibetube(_new_day: int, _wake_hour: float) -> void:
	var paid: int = clip_capture.simulator.process_daily_payout(player.needs)
	if paid > 0 and hud != null:
		hud.show_toast("VibeTube creditou +$ %d hoje!" % paid, 3.5)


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
