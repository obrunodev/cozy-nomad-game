extends Node
## Configurações persistentes de áudio, câmera, ritmo do dia e vídeo (Autoload GameSettings).

const DEFAULT_SETTINGS_PATH: String = "user://settings.cfg"
const DEFAULT_DAY_DURATION_SECONDS: float = 1200.0
const MIN_DAY_DURATION_SECONDS: float = 120.0
const MAX_DAY_DURATION_SECONDS: float = 7200.0

var master_volume: float = 0.85
var sfx_volume: float = 0.90
var ambience_volume: float = 0.90
var music_volume: float = 0.70
var ui_volume: float = 0.85
var mouse_sensitivity: float = 0.0025
var day_duration_seconds: float = DEFAULT_DAY_DURATION_SECONDS
var fullscreen: bool = false
var vsync: bool = true
var _ambience_sheltered: bool = false


func _ready() -> void:
	if not _is_test_session():
		load_settings(DEFAULT_SETTINGS_PATH)
	apply_all()


## Carrega preferências de um arquivo ConfigFile com validação defensiva.
func load_settings(path: String = DEFAULT_SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	var err: Error = cfg.load(path)
	if err != OK:
		return err
	master_volume = _read_clamped_float(cfg, "audio", "master_volume", master_volume, 0.0, 1.0)
	sfx_volume = _read_clamped_float(cfg, "audio", "sfx_volume", sfx_volume, 0.0, 1.0)
	ambience_volume = _read_clamped_float(cfg, "audio", "ambience_volume", ambience_volume, 0.0, 1.0)
	music_volume = _read_clamped_float(cfg, "audio", "music_volume", music_volume, 0.0, 1.0)
	ui_volume = _read_clamped_float(cfg, "audio", "ui_volume", ui_volume, 0.0, 1.0)
	mouse_sensitivity = _read_clamped_float(cfg, "controls", "mouse_sensitivity", mouse_sensitivity, 0.0005, 0.02)
	day_duration_seconds = _read_clamped_float(
		cfg, "gameplay", "day_duration_seconds", day_duration_seconds, MIN_DAY_DURATION_SECONDS, MAX_DAY_DURATION_SECONDS
	)
	fullscreen = _read_bool(cfg, "display", "fullscreen", fullscreen)
	vsync = _read_bool(cfg, "display", "vsync", vsync)
	apply_all()
	return OK


## Salva preferências no arquivo informado (em testes, passe um caminho isolado por PID).
func save_settings(path: String = DEFAULT_SETTINGS_PATH) -> Error:
	var cfg := ConfigFile.new()
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "sfx_volume", sfx_volume)
	cfg.set_value("audio", "ambience_volume", ambience_volume)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.set_value("audio", "ui_volume", ui_volume)
	cfg.set_value("controls", "mouse_sensitivity", mouse_sensitivity)
	cfg.set_value("gameplay", "day_duration_seconds", day_duration_seconds)
	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "vsync", vsync)
	return cfg.save(path)


## Aplica volumes de áudio e opções de vídeo compatíveis com o ambiente atual.
func apply_all() -> void:
	apply_audio()
	apply_display()


func apply_audio() -> void:
	_set_bus_linear_volume(&"Master", master_volume)
	_set_bus_linear_volume(&"SFX", sfx_volume)
	_set_bus_linear_volume(&"Ambience", ambience_volume)
	_set_bus_linear_volume(&"Music", music_volume)
	_set_bus_linear_volume(&"UI", ui_volume)
	set_ambience_sheltered(_ambience_sheltered)


func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var vsync_mode: DisplayServer.VSyncMode = (
		DisplayServer.VSYNC_ENABLED if vsync else DisplayServer.VSYNC_DISABLED
	)
	DisplayServer.window_set_vsync_mode(vsync_mode)
	var target_mode: DisplayServer.WindowMode = (
		DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	)
	if DisplayServer.window_get_mode() != target_mode:
		DisplayServer.window_set_mode(target_mode)


## Ativa ou desativa o filtro passa-baixa do barramento Ambience (efeito abrigo dentro da barraca/veículo).
func set_ambience_sheltered(sheltered: bool) -> void:
	_ambience_sheltered = sheltered
	var bus_idx: int = AudioServer.get_bus_index(&"Ambience")
	if bus_idx < 0:
		return
	var effect_count: int = AudioServer.get_bus_effect_count(bus_idx)
	for i: int in effect_count:
		var effect: AudioEffect = AudioServer.get_bus_effect(bus_idx, i)
		if effect is AudioEffectLowPassFilter:
			AudioServer.set_bus_effect_enabled(bus_idx, i, sheltered)
			return


func is_ambience_sheltered() -> bool:
	return _ambience_sheltered


func _set_bus_linear_volume(bus_name: StringName, linear: float) -> void:
	var bus_idx: int = AudioServer.get_bus_index(bus_name)
	if bus_idx < 0:
		return
	var clamped: float = clampf(linear, 0.0, 1.0)
	AudioServer.set_bus_mute(bus_idx, clamped <= 0.001)
	AudioServer.set_bus_volume_db(bus_idx, linear_to_db(maxf(clamped, 0.0001)))


func _read_clamped_float(
	cfg: ConfigFile, section: String, key: String, fallback: float, min_val: float, max_val: float
) -> float:
	var raw: Variant = cfg.get_value(section, key, fallback)
	if raw is float or raw is int:
		return clampf(float(raw), min_val, max_val)
	return fallback


func _read_bool(cfg: ConfigFile, section: String, key: String, fallback: bool) -> bool:
	var raw: Variant = cfg.get_value(section, key, fallback)
	if raw is bool:
		return bool(raw)
	return fallback


func _is_test_session() -> bool:
	for arg: String in OS.get_cmdline_user_args():
		if arg.ends_with("-test") or arg == "--check-tools" or arg == "--bench" or arg.begins_with("--gallery"):
			return true
	return false
