class_name CampTripod
extends Node3D
## Tripé de celular com Camera3D dedicada: Modo Vlog 3ª Pessoa (8 s) e Modo Time-Lapse (1,5 h em ~4 s).

signal interaction_requested(tripod: CampTripod, actor: Node)
signal recording_finished(clip: ClipData, mode: StringName)
signal recording_cancelled(reason: String)

const MODE_NONE: StringName = &""
const MODE_VLOG: StringName = &"vlog"
const MODE_TIMELAPSE: StringName = &"timelapse"
const VLOG_DURATION_SEC: float = 8.0
const TIMELAPSE_DURATION_SEC: float = 4.0
const TIMELAPSE_ADVANCE_HOURS: float = 1.5
const MAX_RECORD_DISTANCE: float = 18.0

var recording_mode: StringName = MODE_NONE
var elapsed_sec: float = 0.0
var total_duration_sec: float = 0.0

var _player: PlayerController = null
var _capture: ClipCapture = null
var _lighting: WorldLighting = null
var _weather: WeatherSystem = null
var _hud: GameHUD = null
var _rec_led: MeshInstance3D = null
var _tl_hours_applied: float = 0.0
var _start_lighting_paused: bool = false

@onready var visual_root: Node3D = %VisualRoot
@onready var camera_anchor: Marker3D = %CameraAnchor
@onready var tripod_camera: Camera3D = %TripodCamera


func _ready() -> void:
	add_to_group(&"interactables")
	if visual_root != null and visual_root.get_child_count() == 0:
		var mi := MeshInstance3D.new()
		mi.name = "CameraTripodMesh"
		mi.mesh = CampExtraMeshes.get_camera_tripod_mesh()
		visual_root.add_child(mi)

		var led := MeshInstance3D.new()
		led.name = "RecLedMesh"
		var led_box := BoxMesh.new()
		led_box.size = Vector3(0.022, 0.022, 0.014)
		var lmat := StandardMaterial3D.new()
		lmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		lmat.albedo_color = Color(1.0, 0.22, 0.18)
		lmat.disable_fog = true
		led_box.material = lmat
		led.mesh = led_box
		led.position = Vector3(0.065, 1.405, -0.056)
		led.visible = false
		visual_root.add_child(led)
		_rec_led = led

	if tripod_camera != null:
		tripod_camera.cull_mask = PlayerCameraRig.ALL_RENDER_LAYERS
		tripod_camera.far = 1400.0
		tripod_camera.fov = 62.0
		tripod_camera.current = false


func _exit_tree() -> void:
	if is_recording():
		cancel_recording("")


func get_interaction_position() -> Vector3:
	return global_position + Vector3(0.0, 1.10, 0.0)


func get_interaction_prompt() -> String:
	return "[E] Gravar no Tripé" if not is_recording() else "[Esc] Encerrar gravação no Tripé"


func can_interact(_actor: Node) -> bool:
	return not is_recording()


func interact(actor: Node) -> void:
	if not is_recording():
		interaction_requested.emit(self, actor)


func is_recording() -> bool:
	return recording_mode != MODE_NONE


func get_remaining_seconds() -> float:
	return maxf(0.0, total_duration_sec - elapsed_sec)


func start_vlog(player: PlayerController, capture: ClipCapture, hud: GameHUD = null) -> bool:
	return _begin_recording(MODE_VLOG, VLOG_DURATION_SEC, player, capture, null, null, hud)


func start_timelapse(
	player: PlayerController,
	capture: ClipCapture,
	lighting: WorldLighting,
	weather: WeatherSystem = null,
	hud: GameHUD = null
) -> bool:
	return _begin_recording(MODE_TIMELAPSE, TIMELAPSE_DURATION_SEC, player, capture, lighting, weather, hud)


func cancel_recording(reason: String = "Gravação no tripé encerrada.") -> void:
	if not is_recording():
		return
	_restore_player_and_camera()
	if not reason.is_empty():
		if _hud != null:
			_hud.show_toast(reason, 2.8)
		recording_cancelled.emit(reason)


func _process(delta: float) -> void:
	if is_recording():
		step_recording(delta)


## Avança o temporizador do tripé (pode ser chamado diretamente em testes determinísticos).
func step_recording(delta: float) -> void:
	if not is_recording() or delta <= 0.0:
		return

	if _player == null or not is_instance_valid(_player):
		cancel_recording("")
		return
	if _player.global_position.distance_to(global_position) > MAX_RECORD_DISTANCE:
		cancel_recording("Você se afastou > 18 m do tripé; câmera restaurada.")
		return
	if (
		_player.current_state == PlayerController.PlayerState.CAMP_SHELTER
		or _player.current_state == PlayerController.PlayerState.DRIVING_VEHICLE
		or _player.is_ui_menu_open(&"pause")
		or _player.is_ui_menu_open(&"vibetube")
		or _player.is_ui_menu_open(&"village")
		or _player.is_ui_menu_open(&"wardrobe")
	):
		cancel_recording("Gravação no tripé encerrada.")
		return

	elapsed_sec += delta
	if _rec_led != null:
		_rec_led.visible = fmod(elapsed_sec * 3.0, 1.0) < 0.65

	if recording_mode == MODE_TIMELAPSE and _lighting != null:
		var target_frac: float = clampf(elapsed_sec / maxf(total_duration_sec, 0.01), 0.0, 1.0)
		var target_h: float = TIMELAPSE_ADVANCE_HOURS * target_frac
		var step_h: float = maxf(0.0, target_h - _tl_hours_applied)
		if step_h > 0.0:
			_tl_hours_applied = target_h
			_lighting.advance_hours(step_h)
		if _weather != null and _weather.auto_cycle:
			_weather.sync_to_forecast(false)

	if elapsed_sec >= total_duration_sec:
		_complete_recording()


func _begin_recording(
	mode: StringName,
	duration_s: float,
	player: PlayerController,
	capture: ClipCapture,
	lighting: WorldLighting,
	weather: WeatherSystem,
	hud: GameHUD
) -> bool:
	if is_recording() or player == null or tripod_camera == null:
		return false
	recording_mode = mode
	elapsed_sec = 0.0
	total_duration_sec = duration_s
	_player = player
	_capture = capture
	_lighting = lighting
	_weather = weather
	_hud = hud
	_tl_hours_applied = 0.0
	_start_lighting_paused = _lighting.paused if _lighting != null else false
	if mode == MODE_TIMELAPSE and _lighting != null:
		_lighting.paused = true

	if camera_anchor != null:
		tripod_camera.global_transform = camera_anchor.global_transform
	tripod_camera.cull_mask = PlayerCameraRig.ALL_RENDER_LAYERS
	tripod_camera.current = true
	tripod_camera.reset_physics_interpolation()

	if mode == MODE_VLOG:
		_player.set_tripod_move_override(true, global_rotation.y)
		if _hud != null:
			_hud.show_toast("● Vlog no Tripé (8 s) · Mova-se no quadro! · [Esc] Encerrar", 3.0)
	else:
		if _hud != null:
			_hud.show_toast("⏱ Time-Lapse (1,5 h) gravando... · [Esc] Cancelar", 3.0)
	if _rec_led != null:
		_rec_led.visible = true
	return true


func _complete_recording() -> void:
	var mode_done: StringName = recording_mode
	var cap: ClipCapture = _capture
	var cam_ref: Camera3D = tripod_camera
	var clip: ClipData = null
	if cap != null:
		clip = cap.capture_tripod_clip(mode_done, cam_ref)
	_restore_player_and_camera()
	if _hud != null and clip != null:
		_hud.show_toast("Clipe do Tripé gravado: %s (+%.0f pts)" % [clip.label, clip.base_points], 3.4)
	recording_finished.emit(clip, mode_done)


func _restore_player_and_camera() -> void:
	var was_tl: bool = recording_mode == MODE_TIMELAPSE
	recording_mode = MODE_NONE
	elapsed_sec = 0.0
	total_duration_sec = 0.0
	if _rec_led != null:
		_rec_led.visible = false
	if was_tl and _lighting != null and is_instance_valid(_lighting):
		_lighting.paused = _start_lighting_paused
	if tripod_camera != null:
		tripod_camera.current = false
	if _player != null and is_instance_valid(_player):
		_player.set_tripod_move_override(false)
		_player.activate_camera()
	_player = null
	_capture = null
	_lighting = null
	_weather = null
