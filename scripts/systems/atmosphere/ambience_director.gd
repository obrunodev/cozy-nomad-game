class_name AmbienceDirector
extends Node3D
## Diretor de áudio ambiente: AudioStreamSynchronized em 5 camadas + filtro de abrigo + eventos noturnos raros.

const STREAM_WIND: int = 0
const STREAM_RIVER: int = 1
const STREAM_RAIN_OPEN: int = 2
const STREAM_RAIN_SHELTER: int = 3
const STREAM_CRICKETS: int = 4

const SILENT_DB: float = -60.0

var scheduler: AmbienceScheduler = AmbienceScheduler.new()
var sync_stream: AudioStreamSynchronized = null
var ambience_player: AudioStreamPlayer = null
var rare_player: AudioStreamPlayer3D = null
var last_rare_event_id: StringName = &""
var last_rare_event_age: float = 999.0

var _layout: ValleyLayout = null
var _mask: SurfaceMask = null
var _lighting: WorldLighting = null
var _weather: WeatherSystem = null
var _player: PlayerController = null
var _rare_randomizers: Dictionary[StringName, AudioStreamRandomizer] = {}
var _current_vols: PackedFloat32Array = PackedFloat32Array([-18.0, SILENT_DB, SILENT_DB, SILENT_DB, SILENT_DB])


func _ready() -> void:
	_build_synchronized_ambience()
	_build_rare_event_player()


func setup(
	layout: ValleyLayout,
	mask: SurfaceMask,
	lighting: WorldLighting,
	weather: WeatherSystem,
	player: PlayerController
) -> void:
	_layout = layout
	_mask = mask
	_lighting = lighting
	_weather = weather
	_player = player
	if ambience_player != null and not ambience_player.playing:
		ambience_player.play()
	_update_layers(1.0)


func is_rare_event_recent(max_age_sec: float = 12.0) -> bool:
	return not last_rare_event_id.is_empty() and last_rare_event_age <= max_age_sec


func trigger_rare_event_now(event_id: StringName, world_pos: Vector3) -> void:
	last_rare_event_id = event_id
	last_rare_event_age = 0.0
	if rare_player != null and _rare_randomizers.has(event_id):
		rare_player.global_position = world_pos
		rare_player.stream = _rare_randomizers[event_id]
		rare_player.play()
	Events.rare_night_event_triggered.emit(event_id, world_pos)


func _process(delta: float) -> void:
	last_rare_event_age += delta
	_update_layers(delta)
	_step_rare_events(delta)


func _update_layers(delta: float) -> void:
	if sync_stream == null:
		return

	var pos: Vector3 = _player.global_position if (_player != null and is_instance_valid(_player)) else Vector3.ZERO
	var sheltered: bool = _player.is_sheltered if (_player != null and is_instance_valid(_player)) else false
	var rain_t: float = _weather.rain_intensity if _weather != null else 0.0
	var hour_val: float = _lighting.hour if _lighting != null else 12.0

	var river_prox: float = 0.0
	if _layout != null:
		var wdist: float = maxf(_layout.water_distance(pos.x, pos.z), 0.0)
		river_prox = clampf(1.0 - (wdist / 95.0), 0.0, 1.0)

	var night_t: float = 0.0
	if hour_val >= 20.0 or hour_val <= 5.0:
		night_t = 1.0
	elif hour_val > 18.5 and hour_val < 20.0:
		night_t = (hour_val - 18.5) / 1.5
	elif hour_val > 5.0 and hour_val < 6.5:
		night_t = 1.0 - ((hour_val - 5.0) / 1.5)
	# Chuva forte abafa os grilos naturalmente
	night_t *= (1.0 - rain_t * 0.75)

	var targets: PackedFloat32Array = PackedFloat32Array([
		lerpf(-18.0, -12.0, rain_t * 0.5),                                  # Vento
		lerpf(SILENT_DB, -10.0, river_prox) if river_prox > 0.02 else SILENT_DB, # Rio
		lerpf(SILENT_DB, -11.0, rain_t * (0.25 if sheltered else 1.0)),     # Chuva aberta
		lerpf(SILENT_DB, -8.5, rain_t * (1.0 if sheltered else 0.0)),       # Chuva na lona/teto
		lerpf(SILENT_DB, -16.0, night_t) if night_t > 0.02 else SILENT_DB,  # Grilos noturnos
	])

	var rate: float = clampf(delta * 3.5, 0.0, 1.0)
	for idx: int in 5:
		_current_vols[idx] = lerpf(_current_vols[idx], targets[idx], rate)
		sync_stream.set_sync_stream_volume(idx, _current_vols[idx])


func _step_rare_events(delta: float) -> void:
	if _player == null or not is_instance_valid(_player) or _lighting == null or _mask == null:
		return
	var pos: Vector3 = _player.global_position
	var surf: int = _mask.get_surface_at(pos.x, pos.z)
	var in_forest: bool = (
		surf == SurfaceMask.SurfaceType.FOREST_FLOOR
		or surf == SurfaceMask.SurfaceType.NATURAL_GRASS
		or surf == SurfaceMask.SurfaceType.SAND_BANK
	)
	var engine_running: bool = _player.current_state == PlayerController.PlayerState.DRIVING_VEHICLE
	var fwd: Vector3 = -_player.camera.global_transform.basis.z if _player.camera != null else Vector3.FORWARD

	var trigger: AmbienceScheduler.TriggerResult = scheduler.step(
		delta, _lighting.hour, in_forest, engine_running, pos, fwd
	)
	if trigger != null:
		trigger_rare_event_now(trigger.event_id, trigger.world_position)


func _build_synchronized_ambience() -> void:
	sync_stream = AudioStreamSynchronized.new()
	sync_stream.stream_count = 5
	sync_stream.set_sync_stream(STREAM_WIND, ProceduralAudioBank.get_wind_loop())
	sync_stream.set_sync_stream(STREAM_RIVER, ProceduralAudioBank.get_river_loop())
	sync_stream.set_sync_stream(STREAM_RAIN_OPEN, ProceduralAudioBank.get_rain_open_loop())
	sync_stream.set_sync_stream(STREAM_RAIN_SHELTER, ProceduralAudioBank.get_rain_shelter_loop())
	sync_stream.set_sync_stream(STREAM_CRICKETS, ProceduralAudioBank.get_crickets_loop())
	for idx: int in 5:
		sync_stream.set_sync_stream_volume(idx, _current_vols[idx])

	ambience_player = AudioStreamPlayer.new()
	ambience_player.name = "AmbienceSyncPlayer"
	ambience_player.bus = &"Ambience"
	ambience_player.stream = sync_stream
	add_child(ambience_player)


func _build_rare_event_player() -> void:
	for event_id: StringName in [&"owl_call", &"distant_animal", &"branch_snap", &"subtle_footsteps"]:
		_rare_randomizers[event_id] = ProceduralAudioBank.build_rare_event_randomizer(event_id)

	rare_player = AudioStreamPlayer3D.new()
	rare_player.name = "RareNightEventPlayer3D"
	rare_player.bus = &"SFX"
	rare_player.unit_size = 12.0
	rare_player.max_distance = 68.0
	rare_player.volume_db = -6.0
	add_child(rare_player)
