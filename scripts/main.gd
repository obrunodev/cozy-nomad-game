extends Node
## Raiz fina de bootstrap: roteia flags CLI de teste ou inicia GameSession interativa.

const TOOLS_DIR: String = "res://scripts/tools"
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
	"--progression-test": "res://scripts/tools/progression_test.gd",
	"--fishing-test": "res://scripts/tools/fishing_test.gd",
	"--social-test": "res://scripts/tools/social_test.gd",
	"--bench": "res://scripts/tools/bench_test.gd",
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
	var session := GameSession.new()
	session.name = "GameSession"
	add_child(session)
	session.build_session(true)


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
