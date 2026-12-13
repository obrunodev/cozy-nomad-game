class_name TestRunner
extends Node
## Base genérica para suítes de teste automatizado em Godot 4.7+.

var main: Node = null
var shots_dir: String = ""
var fails: int = 0
var checks_run: int = 0
var is_headless: bool = false
var _temp_files: Array[String] = []


func setup(main_node: Node) -> void:
	main = main_node
	is_headless = DisplayServer.get_name() == "headless"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			shots_dir = arg.substr(8)


## Ponto de entrada sobrescrito por cada suíte filha.
func run() -> void:
	finish()


## Valida uma invariante; imprime "[FALHOU] ..." se der errado e incrementa contador de falhas.
func check(ok: bool, what: String) -> bool:
	checks_run += 1
	if not ok:
		fails += 1
		print("[FALHOU] ", what)
	return ok


## Compara floats com tolerância explícita.
func check_near(actual: float, expected: float, eps: float, what: String) -> bool:
	return check(
		absf(actual - expected) <= eps,
		"%s (esperado %.4f ± %.4f, obtido %.4f)" % [what, expected, eps, actual]
	)


## Encerra o teste limpando arquivos temporários e retornando código de saída compatível com Testar.ps1.
func finish() -> void:
	_cleanup_temp_files()
	var status: String = "tudo certo" if fails == 0 else "FALHOU"
	print("[teste] %s: %d verificação(ões), %d falha(s)" % [status, checks_run, fails])
	get_tree().quit(1 if fails > 0 else 0)


## Cria um RandomNumberGenerator determinístico com seed explícita.
func make_rng(seed_value: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	return rng


## Gera um caminho temporário isolado por PID em user:// (nunca toque no save real do jogador).
func temp_user_path(prefix: String, ext: String = "json") -> String:
	var path: String = "user://%s_%d.%s" % [prefix, OS.get_process_id(), ext]
	if not _temp_files.has(path):
		_temp_files.append(path)
	return path


func wait_seconds(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func wait_frames(count: int = 2) -> void:
	for _i: int in count:
		await get_tree().process_frame


func wait_physics_frames(count: int = 2) -> void:
	for _i: int in count:
		await get_tree().physics_frame


## Captura screenshot do viewport principal quando rodando com janela e --shots=PASTA.
func take_shot(shot_name: String) -> void:
	if is_headless or shots_dir.is_empty():
		return
	await wait_frames(2)
	var img: Image = get_viewport().get_texture().get_image()
	if img == null:
		check(false, "Falha ao capturar imagem da tela: " + shot_name)
		return
	var file_path: String = shots_dir.path_join(shot_name + ".png")
	var err: Error = img.save_png(file_path)
	check(err == OK, "Falha ao salvar screenshot %s (err=%d)" % [file_path, err])


func _cleanup_temp_files() -> void:
	if OS.get_cmdline_user_args().has("--keep-test-file"):
		return
	for p: String in _temp_files:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
		for suffix: String in [".tmp", ".bak", ".corrompido"]:
			var extra: String = p + suffix
			if FileAccess.file_exists(extra):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(extra))
	_temp_files.clear()
