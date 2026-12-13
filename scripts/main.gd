extends Node
## Raiz fina de bootstrap: roteia flags CLI de teste (sem lógica de gameplay nem de testes aqui).

const TOOLS_DIR: String = "res://scripts/tools"
const VALLEY_WORLD_SCENE: PackedScene = preload("res://scenes/world/valley_world.tscn")
const PLAYER_SCENE: PackedScene = preload("res://scenes/player/player.tscn")
const BICYCLE_SCENE: PackedScene = preload("res://scenes/vehicles/bicycle.tscn")
const HUD_SCENE: PackedScene = preload("res://scenes/ui/game_hud.tscn")
const CAMP_UI_SCENE: PackedScene = preload("res://scenes/ui/camp_ui.tscn")
const VILLAGE_UI_SCENE: PackedScene = preload("res://scenes/ui/village_ui.tscn")
const VIBETUBE_UI_SCENE: PackedScene = preload("res://scenes/ui/vibetube_ui.tscn")
const TEST_ROUTES: Dictionary[String, String] = {
	"--smoke-test": "res://scripts/tools/smoke_test.gd",
	"--save-test": "res://scripts/tools/save_test.gd",
	"--map-test": "res://scripts/tools/map_test.gd",
	"--gallery": "res://scripts/tools/asset_gallery.gd",
	"--drive-test": "res://scripts/tools/drive_test.gd",
	"--camp-test": "res://scripts/tools/camp_test.gd",
	"--lighting-test": "res://scripts/tools/lighting_test.gd",
	"--sound-test": "res://scripts/tools/sound_test.gd",
	"--vibetube-test": "res://scripts/tools/vibetube_test.gd",
}


func _ready() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	if args.has("--check-tools"):
		call_deferred("_run_check_tools")
		return

	for flag: String in TEST_ROUTES.keys():
		if args.has(flag):
			call_deferred("_launch_test_suite", TEST_ROUTES[flag])
			return

	if DisplayServer.get_name() != "headless":
		call_deferred("_boot_interactive_game")


func _boot_interactive_game() -> void:
	var world: ValleyWorld = VALLEY_WORLD_SCENE.instantiate() as ValleyWorld
	add_child(world)

	var player: PlayerController = PLAYER_SCENE.instantiate() as PlayerController
	add_child(player)
	player.setup(world.get_surface_mask())
	var spawn_x: float = ValleyLayout.VILLAGE_CENTER.x + 28.0
	var spawn_z: float = ValleyLayout.VILLAGE_CENTER.y
	player.teleport_to(Vector3(spawn_x, world.height_at(spawn_x, spawn_z) + 0.08, spawn_z), -PI * 0.5)
	player.activate_camera()

	var bike: BicycleController = BICYCLE_SCENE.instantiate() as BicycleController
	add_child(bike)
	bike.global_position = Vector3(spawn_x + 3.5, world.height_at(spawn_x + 3.5, spawn_z) + 0.05, spawn_z)
	bike.global_rotation = Vector3(0.0, -PI * 0.5, 0.0)
	bike.reset_physics_interpolation()

	var hud: GameHUD = HUD_SCENE.instantiate() as GameHUD
	add_child(hud)
	hud.setup(player)

	var camp_mgr := CampManager.new()
	camp_mgr.name = "CampManager"
	add_child(camp_mgr)
	camp_mgr.setup(world, player)

	var camp_ui: CampUI = CAMP_UI_SCENE.instantiate() as CampUI
	add_child(camp_ui)
	camp_ui.setup(camp_mgr, player, hud)

	var lighting := WorldLighting.new()
	lighting.name = "WorldLighting"
	add_child(lighting)
	lighting.setup(world.world_environment, world.sun_light)
	camp_mgr.sleep_completed.connect(lighting.set_time)

	var weather := WeatherSystem.new()
	weather.name = "WeatherSystem"
	add_child(weather)
	weather.setup(lighting, player, player)

	var ambience := AmbienceDirector.new()
	ambience.name = "AmbienceDirector"
	add_child(ambience)
	ambience.setup(world.layout, world.get_surface_mask(), lighting, weather, player)

	var village_mgr := VillageManager.new()
	village_mgr.name = "VillageManager"
	add_child(village_mgr)
	village_mgr.setup(world, player, hud)

	var village_ui: VillageUI = VILLAGE_UI_SCENE.instantiate() as VillageUI
	add_child(village_ui)
	village_ui.setup(village_mgr, player, hud)

	var clip_capture := ClipCapture.new()
	clip_capture.name = "ClipCapture"
	add_child(clip_capture)
	clip_capture.setup(world, player, camp_mgr, lighting, weather, ambience)
	camp_mgr.sleep_completed.connect(func(_new_day: int, _wake_h: float) -> void:
		var paid: int = clip_capture.simulator.process_daily_payout(player.needs)
		if paid > 0:
			hud.show_toast("VibeTube pagou +$ %d hoje!" % paid, 3.5)
	)

	var vt_ui: VibeTubeUI = VIBETUBE_UI_SCENE.instantiate() as VibeTubeUI
	add_child(vt_ui)
	vt_ui.setup(clip_capture, player, hud, lighting)


func _run_check_tools() -> void:
	var dir: DirAccess = DirAccess.open(TOOLS_DIR)
	if dir == null:
		print("[FALHOU] Pasta de ferramentas não encontrada: ", TOOLS_DIR)
		get_tree().quit(1)
		return

	var errors: int = 0
	var checked: int = 0
	dir.list_dir_begin()
	var file_name: String = dir.get_next()
	while not file_name.is_empty():
		if not dir.current_is_dir() and file_name.ends_with(".gd"):
			var script_path: String = TOOLS_DIR.path_join(file_name)
			var loaded: Resource = ResourceLoader.load(script_path)
			checked += 1
			if not (loaded is GDScript):
				errors += 1
				print("[FALHOU] Falha ao compilar ferramenta: ", script_path)
			else:
				var gd_script: GDScript = loaded as GDScript
				if not gd_script.can_instantiate():
					errors += 1
					print("[FALHOU] Ferramenta não instanciável: ", script_path)
		file_name = dir.get_next()
	dir.list_dir_end()

	if checked == 0:
		errors += 1
		print("[FALHOU] Nenhuma ferramenta encontrada em ", TOOLS_DIR)

	print("[check-tools] %d script(s) verificado(s), %d erro(s)" % [checked, errors])
	get_tree().quit(1 if errors > 0 else 0)


func _launch_test_suite(script_path: String) -> void:
	var loaded: Resource = ResourceLoader.load(script_path)
	if not (loaded is GDScript):
		print("[FALHOU] Não foi possível carregar a suíte: ", script_path)
		get_tree().quit(1)
		return

	var gd_script: GDScript = loaded as GDScript
	var instance: Variant = gd_script.new()
	if not (instance is TestRunner):
		print("[FALHOU] Suíte não herda de TestRunner: ", script_path)
		get_tree().quit(1)
		return

	var runner: TestRunner = instance as TestRunner
	add_child(runner)
	runner.setup(self)
	runner.run()
