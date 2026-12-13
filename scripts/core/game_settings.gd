extends Node
## Configurações persistentes de áudio, câmera, ritmo do dia, FPS e gráficos (Autoload GameSettings).

signal settings_changed

const DEFAULT_SETTINGS_PATH: String = "user://settings.cfg"
const DEFAULT_DAY_DURATION_SECONDS: float = 1200.0
const MIN_DAY_DURATION_SECONDS: float = 120.0
const MAX_DAY_DURATION_SECONDS: float = 7200.0
const ALLOWED_FPS_LIMITS: Array[int] = [30, 60, 120, 0]

var master_volume: float = 0.85
var sfx_volume: float = 0.90
var ambience_volume: float = 0.90
var music_volume: float = 0.70
var ui_volume: float = 0.85

var mouse_sensitivity: float = 0.0025
var day_duration_seconds: float = DEFAULT_DAY_DURATION_SECONDS
var head_bob_enabled: bool = true
var fov: float = 68.0

var fullscreen: bool = false
var vsync: bool = true
var max_fps: int = 0 # 0 = ilimitado; valores suportados: 30, 60, 120, 0
var render_scale: float = 1.0 # 0.75, 0.85, 1.0
var msaa_level: int = 1 # 0 = Desligado, 1 = 2x, 2 = 4x
var shadow_quality: int = 1 # 0 = Baixa, 1 = Média, 2 = Alta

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
	head_bob_enabled = _read_bool(cfg, "controls", "head_bob_enabled", head_bob_enabled)
	fov = _read_clamped_float(cfg, "controls", "fov", fov, 58.0, 92.0)

	day_duration_seconds = _read_clamped_float(
		cfg, "gameplay", "day_duration_seconds", day_duration_seconds, MIN_DAY_DURATION_SECONDS, MAX_DAY_DURATION_SECONDS
	)

	fullscreen = _read_bool(cfg, "display", "fullscreen", fullscreen)
	vsync = _read_bool(cfg, "display", "vsync", vsync)
	max_fps = _sanitize_fps_limit(_read_int(cfg, "display", "max_fps", max_fps))
	render_scale = _read_clamped_float(cfg, "display", "render_scale", render_scale, 0.60, 1.0)
	msaa_level = clampi(_read_int(cfg, "display", "msaa_level", msaa_level), 0, 2)
	shadow_quality = clampi(_read_int(cfg, "display", "shadow_quality", shadow_quality), 0, 2)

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
	cfg.set_value("controls", "head_bob_enabled", head_bob_enabled)
	cfg.set_value("controls", "fov", fov)

	cfg.set_value("gameplay", "day_duration_seconds", day_duration_seconds)

	cfg.set_value("display", "fullscreen", fullscreen)
	cfg.set_value("display", "vsync", vsync)
	cfg.set_value("display", "max_fps", _sanitize_fps_limit(max_fps))
	cfg.set_value("display", "render_scale", render_scale)
	cfg.set_value("display", "msaa_level", msaa_level)
	cfg.set_value("display", "shadow_quality", shadow_quality)
	return cfg.save(path)


## Salva no arquivo padrão apenas fora de sessões de teste automatizado.
func save_if_interactive() -> void:
	if not _is_test_session():
		save_settings(DEFAULT_SETTINGS_PATH)


func set_fps_limit(limit: int) -> void:
	max_fps = _sanitize_fps_limit(limit)
	apply_display()


## Aplica volumes de áudio e opções de vídeo compatíveis com o ambiente atual.
func apply_all() -> void:
	_apply_audio_internal()
	_apply_display_internal()
	settings_changed.emit()


func apply_audio() -> void:
	_apply_audio_internal()
	settings_changed.emit()


func apply_display() -> void:
	_apply_display_internal()
	settings_changed.emit()


func _apply_audio_internal() -> void:
	_set_bus_linear_volume(&"Master", master_volume)
	_set_bus_linear_volume(&"SFX", sfx_volume)
	_set_bus_linear_volume(&"Ambience", ambience_volume)
	_set_bus_linear_volume(&"Music", music_volume)
	_set_bus_linear_volume(&"UI", ui_volume)
	set_ambience_sheltered(_ambience_sheltered)


func _apply_display_internal() -> void:
	max_fps = _sanitize_fps_limit(max_fps)
	Engine.max_fps = max_fps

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

	if is_inside_tree() and get_tree() != null and get_tree().root != null:
		var root_vp: Window = get_tree().root
		root_vp.scaling_3d_scale = clampf(render_scale, 0.60, 1.0)
		match msaa_level:
			0:
				root_vp.msaa_3d = Viewport.MSAA_DISABLED
			2:
				root_vp.msaa_3d = Viewport.MSAA_4X
			_:
				root_vp.msaa_3d = Viewport.MSAA_2X

		var sh_size: int = 1024 if shadow_quality <= 0 else (2048 if shadow_quality == 1 else 4096)
		RenderingServer.directional_shadow_atlas_set_size(sh_size, true)
		root_vp.positional_shadow_atlas_size = sh_size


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


func _sanitize_fps_limit(val: int) -> int:
	if ALLOWED_FPS_LIMITS.has(val):
		return val
	return 0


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


func _read_int(cfg: ConfigFile, section: String, key: String, fallback: int) -> int:
	var raw: Variant = cfg.get_value(section, key, fallback)
	if raw is int or raw is float:
		return int(raw)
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
