class_name CozyMusicStinger
extends Node
## Reprodutor pontual de dedilhado acústico no barramento Music (sem poluir o silêncio da mata).
## Dispara com cooldown mínimo de 5 min no amanhecer (06:30), 1ª descoberta cênica, vídeo viral e Noite do Violão.

const MIX_RATE: int = 16000
const STINGER_DURATION_SEC: float = 28.0
const MIN_COOLDOWN_SEC: float = 300.0
const FADE_IN_SEC: float = 2.5
const FADE_OUT_SEC: float = 3.5
const TARGET_PEAK_DB: float = -8.0
const PLAYBACK_DB: float = -8.0
const GUITAR_NIGHT_RADIUS: float = 26.0
const FIREPIT_POS: Vector3 = Vector3(-18.5, ValleyLayout.CONVIVENCIA_Y + 0.4, 20.5)
const OPTIONAL_STEM_PATH: String = "res://assets/audio/music/cozy_guitar_stinger.ogg"

static var _cached_guitar_stream: AudioStream = null

var music_player: AudioStreamPlayer = null
var guitar_night_player: AudioStreamPlayer3D = null
var cooldown_remaining: float = 0.0
var last_trigger_reason: StringName = &""

var _player: PlayerController = null
var _camp: CampManager = null
var _lighting: WorldLighting = null
var _clip_capture: ClipCapture = null
var _play_elapsed: float = 0.0
var _stinger_active: bool = false
var _guitar_night_vol: float = -42.0


func _ready() -> void:
	_build_players()
	if not Events.journal_entry_unlocked.is_connected(_on_journal_entry_unlocked):
		Events.journal_entry_unlocked.connect(_on_journal_entry_unlocked)
	if not Events.video_published.is_connected(_on_video_published):
		Events.video_published.connect(_on_video_published)


func _exit_tree() -> void:
	if music_player != null and music_player.playing:
		music_player.stop()
	if guitar_night_player != null and guitar_night_player.playing:
		guitar_night_player.stop()
	if Events.journal_entry_unlocked.is_connected(_on_journal_entry_unlocked):
		Events.journal_entry_unlocked.disconnect(_on_journal_entry_unlocked)
	if Events.video_published.is_connected(_on_video_published):
		Events.video_published.disconnect(_on_video_published)
	if _camp != null and is_instance_valid(_camp) and _camp.sleep_completed.is_connected(_on_sleep_completed):
		_camp.sleep_completed.disconnect(_on_sleep_completed)


func setup(
	_world: ValleyWorld,
	player: PlayerController,
	camp: CampManager,
	lighting: WorldLighting,
	clip_capture: ClipCapture
) -> void:
	_player = player
	_camp = camp
	_lighting = lighting
	_clip_capture = clip_capture
	if _camp != null and not _camp.sleep_completed.is_connected(_on_sleep_completed):
		_camp.sleep_completed.connect(_on_sleep_completed)


func step_cooldown(delta: float) -> void:
	if delta > 0.0:
		cooldown_remaining = maxf(0.0, cooldown_remaining - delta)


func is_stinger_playing() -> bool:
	return _stinger_active and music_player != null and music_player.playing


func is_guitar_night_active_now() -> bool:
	if _lighting == null:
		return false
	var ev: StringName = CampingSchedule.get_event_for_day(_lighting.day_count)
	return ev == CampingSchedule.GUITAR_NIGHT and _lighting.hour >= 19.5 and _lighting.hour <= 23.0


func trigger_stinger(reason: StringName, ignore_cooldown: bool = false) -> bool:
	if not ignore_cooldown and cooldown_remaining > 0.0:
		return false
	if music_player == null:
		return false
	last_trigger_reason = reason
	cooldown_remaining = MIN_COOLDOWN_SEC
	_play_elapsed = 0.0
	_stinger_active = true
	music_player.volume_db = -36.0
	music_player.play()
	return true


func _process(delta: float) -> void:
	step_cooldown(delta)
	_step_stinger_fade(delta)
	_step_guitar_night_proximity(delta)


func _step_stinger_fade(delta: float) -> void:
	if not _stinger_active or music_player == null:
		return
	_play_elapsed += delta
	if not music_player.playing or _play_elapsed >= STINGER_DURATION_SEC:
		music_player.stop()
		_stinger_active = false
		return

	var env: float = 1.0
	if _play_elapsed < FADE_IN_SEC:
		env = clampf(_play_elapsed / FADE_IN_SEC, 0.01, 1.0)
	elif _play_elapsed > STINGER_DURATION_SEC - FADE_OUT_SEC:
		env = clampf((STINGER_DURATION_SEC - _play_elapsed) / FADE_OUT_SEC, 0.01, 1.0)
	music_player.volume_db = lerpf(-34.0, PLAYBACK_DB, env)


func _step_guitar_night_proximity(delta: float) -> void:
	if guitar_night_player == null:
		return
	var active_prox: bool = false
	if is_guitar_night_active_now() and not _stinger_active and _player != null and is_instance_valid(_player):
		active_prox = _player.global_position.distance_to(FIREPIT_POS) <= GUITAR_NIGHT_RADIUS

	var target_db: float = -10.0 if active_prox else -44.0
	_guitar_night_vol = lerpf(_guitar_night_vol, target_db, clampf(delta * 2.5, 0.0, 1.0))
	guitar_night_player.volume_db = _guitar_night_vol
	if active_prox and not guitar_night_player.playing:
		guitar_night_player.play()
	elif not active_prox and _guitar_night_vol <= -40.0 and guitar_night_player.playing:
		guitar_night_player.stop()


func _on_sleep_completed(_new_day: int, wake_hour: float) -> void:
	if absf(wake_hour - 6.5) <= 0.6:
		trigger_stinger(&"dawn")


func _on_journal_entry_unlocked(category: StringName, _entry_id: StringName, _display_name: String) -> void:
	if category == &"scenic_discovery":
		trigger_stinger(&"scenic_discovery")


func _on_video_published(video_id: StringName) -> void:
	if _clip_capture == null:
		return
	for v: VideoData in _clip_capture.simulator.published_videos:
		if v.video_id == video_id and v.went_viral:
			trigger_stinger(&"viral_video")
			return


func _build_players() -> void:
	var stream: AudioStream = get_guitar_stinger_stream()

	music_player = AudioStreamPlayer.new()
	music_player.name = "MusicStingerPlayer"
	music_player.bus = &"Music"
	music_player.stream = stream
	music_player.volume_db = PLAYBACK_DB
	add_child(music_player)

	guitar_night_player = AudioStreamPlayer3D.new()
	guitar_night_player.name = "GuitarNightCampfirePlayer3D"
	guitar_night_player.bus = &"Music"
	guitar_night_player.stream = stream
	guitar_night_player.position = FIREPIT_POS
	guitar_night_player.unit_size = 8.0
	guitar_night_player.max_distance = GUITAR_NIGHT_RADIUS + 4.0
	guitar_night_player.volume_db = -42.0
	add_child(guitar_night_player)


## Retorna stream de dedilhado acústico (~28 s) carregando stem externo se existir ou sintetizando em RAM (pico <= -6 dB).
static func get_guitar_stinger_stream() -> AudioStream:
	if _cached_guitar_stream != null:
		return _cached_guitar_stream
	if ResourceLoader.exists(OPTIONAL_STEM_PATH):
		var loaded: Resource = ResourceLoader.load(OPTIONAL_STEM_PATH)
		if loaded is AudioStream:
			_cached_guitar_stream = loaded as AudioStream
			return _cached_guitar_stream
	_cached_guitar_stream = _synthesize_folk_fingerpicking()
	return _cached_guitar_stream


static func _synthesize_folk_fingerpicking() -> AudioStreamWAV:
	var total_samples: int = int(STINGER_DURATION_SEC * float(MIX_RATE))
	var mix := PackedFloat32Array()
	mix.resize(total_samples)
	mix.fill(0.0)

	# Notas em Hz usadas na progressão folk G - D/F# - Em7 - Cadd9
	var freqs: Dictionary[String, float] = {
		"E2": 82.41, "F#2": 92.50, "G2": 98.00,
		"C3": 130.81, "D3": 146.83, "G3": 196.00,
		"A3": 220.00, "B3": 246.94, "C4": 261.63,
		"D4": 293.66, "E4": 329.63, "F#4": 369.99, "G4": 392.00,
	}
	var note_cache: Dictionary[String, PackedFloat32Array] = {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 90913
	for k: String in freqs.keys():
		note_cache[k] = _karplus_strong_note(freqs[k], 1.75, rng)

	# Cada compasso (3.5 s, 6 tempos suaves) = baixo + arpejo dedilhado
	var bars: Array[Array] = [
		["G2", "D3", "G3", "B3", "D4", "G3"],
		["F#2", "D3", "A3", "D4", "F#4", "A3"],
		["E2", "B3", "E4", "G3", "B3", "E4"],
		["C3", "G3", "D4", "E4", "G4", "D4"],
		["G2", "D3", "B3", "D4", "G4", "D4"],
		["F#2", "D3", "A3", "D4", "E4", "D4"],
		["E2", "B3", "G3", "D4", "B3", "G3"],
		["C3", "G3", "D4", "G3", "G2", "D4"],
	]
	var step_sec: float = STINGER_DURATION_SEC / float(bars.size() * 6)
	var event_idx: int = 0
	for bar: Array in bars:
		for n_idx: int in bar.size():
			var n_name: String = String(bar[n_idx])
			var note_buf: PackedFloat32Array = note_cache[n_name]
			var start_idx: int = int(float(event_idx) * step_sec * float(MIX_RATE))
			var gain: float = 0.92 if n_idx == 0 else 0.70
			var copy_len: int = mini(note_buf.size(), total_samples - start_idx)
			for s: int in copy_len:
				mix[start_idx + s] += note_buf[s] * gain
			event_idx += 1

	# Normalização segura para pico exatamente <= -8 dB + fade-in/out macio
	var peak: float = 0.0001
	for i: int in total_samples:
		peak = maxf(peak, absf(mix[i]))
	var target_lin: float = db_to_linear(TARGET_PEAK_DB)
	var scale_f: float = target_lin / peak
	var fade_in_n: int = int(FADE_IN_SEC * float(MIX_RATE))
	var fade_out_n: int = int(FADE_OUT_SEC * float(MIX_RATE))

	var bytes := PackedByteArray()
	bytes.resize(total_samples * 2)
	for i: int in total_samples:
		var env: float = 1.0
		if i < fade_in_n:
			env = float(i) / float(fade_in_n)
		elif i >= total_samples - fade_out_n:
			env = float(total_samples - i) / float(fade_out_n)
		var sample_f: float = clampf(mix[i] * scale_f * env, -0.45, 0.45)
		var s16: int = clampi(int(sample_f * 32767.0), -32768, 32767)
		bytes[i * 2] = s16 & 0xFF
		bytes[i * 2 + 1] = (s16 >> 8) & 0xFF

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = MIX_RATE
	wav.stereo = false
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = bytes
	return wav


static func _karplus_strong_note(freq_hz: float, duration_sec: float, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n_delay: int = maxi(4, int(roundf(float(MIX_RATE) / freq_hz)))
	var total: int = int(duration_sec * float(MIX_RATE))
	var ring := PackedFloat32Array()
	ring.resize(n_delay)
	var lp_init: float = 0.0
	for i: int in n_delay:
		lp_init = lerpf(lp_init, rng.randf_range(-1.0, 1.0), 0.35)
		ring[i] = lp_init

	var out := PackedFloat32Array()
	out.resize(total)
	var damp: float = 0.9945 if freq_hz < 180.0 else 0.9915
	var idx: int = 0
	var fade_tail: int = maxi(1, total / 8)
	for s: int in total:
		var prev_idx: int = (idx + n_delay - 1) % n_delay
		var val: float = 0.5 * (ring[idx] + ring[prev_idx]) * damp
		ring[idx] = val
		var env: float = 1.0 if s < total - fade_tail else float(total - s) / float(fade_tail)
		out[s] = val * env
		idx = (idx + 1) % n_delay
	return out
